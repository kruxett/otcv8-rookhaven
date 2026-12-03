#include "connection.h"

#include <emscripten/proxying.h>
#include <emscripten/threading.h>
#include <emscripten/websocket.h>

namespace {
std::list<Connection*> connections;

bool onBrowserThread(std::function<void()> callback)
{
    if (emscripten_is_main_browser_thread()) {
        callback();
        return true;
    }
    static emscripten::ProxyingQueue queue;
    return queue.proxySync(emscripten_main_runtime_thread_id(), std::move(callback));
}
}

asio::io_context g_ioService;

// Only this mailbox crosses threads. Connection and its Lua callbacks stay on
// the same dispatcher that handles native game packets.
struct Connection::BrowserSocket
{
    EMSCRIPTEN_WEBSOCKET_T handle = 0;
    std::mutex mutex;
    std::vector<uint8> incoming;
    bool opened = false;
    boost::system::error_code error;

    static bool onOpen(int, const EmscriptenWebSocketOpenEvent*, void* data)
    {
        auto& socket = *static_cast<BrowserSocket*>(data);
        std::lock_guard lock(socket.mutex);
        socket.opened = true;
        return true;
    }

    static bool onMessage(int, const EmscriptenWebSocketMessageEvent* event, void* data)
    {
        auto& socket = *static_cast<BrowserSocket*>(data);
        std::lock_guard lock(socket.mutex);
        if (socket.error)
            return true;
        if (event->isText) {
            socket.error = asio::error::invalid_argument;
        } else if (event->numBytes > RECV_BUFFER_SIZE - socket.incoming.size()) {
            socket.error = asio::error::message_size;
        } else if (event->numBytes) {
            socket.incoming.insert(socket.incoming.end(), event->data, event->data + event->numBytes);
        }
        return true;
    }

    static bool onError(int, const EmscriptenWebSocketErrorEvent*, void* data)
    {
        auto& socket = *static_cast<BrowserSocket*>(data);
        std::lock_guard lock(socket.mutex);
        if (!socket.error)
            socket.error = asio::error::connection_reset;
        return true;
    }

    static bool onClose(int, const EmscriptenWebSocketCloseEvent*, void* data)
    {
        auto& socket = *static_cast<BrowserSocket*>(data);
        std::lock_guard lock(socket.mutex);
        if (!socket.error)
            socket.error = asio::error::eof;
        return true;
    }
};

Connection::Connection() = default;
Connection::~Connection() { close(); }

void Connection::poll()
{
    g_ioService.restart();
    g_ioService.poll();

    // Keep objects alive if a callback releases or closes its own connection.
    std::vector<ConnectionPtr> active;
    active.reserve(connections.size());
    for (auto* connection : connections)
        active.push_back(connection->asConnection());
    for (const auto& connection : active)
        connection->pollBrowserSocket();
}

void Connection::terminate()
{
    while (!connections.empty())
        connections.front()->close();
    g_ioService.stop();
}

void Connection::connect(const std::string&, uint16, const std::function<void()>& callback)
{
    if (m_browserSocket)
        close();
    m_error.clear();
    m_connectCallback = callback;
    m_connecting = true;
    m_deadline = std::chrono::steady_clock::now() + std::chrono::seconds(READ_TIMEOUT);
    auto socket = std::make_shared<BrowserSocket>();
    m_browserSocket = socket;
    connections.push_back(this);

    const char* path = m_browserGameConnection ? "/play/socket/game" : "/play/socket/login";
    bool registered = false;
    onBrowserThread([&] {
        if (!emscripten_websocket_is_supported())
            return;
        EmscriptenWebSocketCreateAttributes attributes{path, "binary", true};
        socket->handle = emscripten_websocket_new(&attributes);
        if (socket->handle <= 0)
            return;
        registered =
            emscripten_websocket_set_onopen_callback(socket->handle, socket.get(), BrowserSocket::onOpen) == EMSCRIPTEN_RESULT_SUCCESS &&
            emscripten_websocket_set_onmessage_callback(socket->handle, socket.get(), BrowserSocket::onMessage) == EMSCRIPTEN_RESULT_SUCCESS &&
            emscripten_websocket_set_onerror_callback(socket->handle, socket.get(), BrowserSocket::onError) == EMSCRIPTEN_RESULT_SUCCESS &&
            emscripten_websocket_set_onclose_callback(socket->handle, socket.get(), BrowserSocket::onClose) == EMSCRIPTEN_RESULT_SUCCESS;
    });
    if (!registered) {
        std::lock_guard lock(socket->mutex);
        socket->error = asio::error::connection_refused;
    }
}

void Connection::close()
{
    auto socket = std::move(m_browserSocket);
    connections.remove(this);
    m_connecting = false;
    m_connected = false;
    m_connectCallback = nullptr;
    m_recvCallback = nullptr;
    m_errorCallback = nullptr;
    m_browserInput.clear();
    if (socket && socket->handle > 0) {
        onBrowserThread([&] {
            emscripten_websocket_set_onopen_callback(socket->handle, nullptr, nullptr);
            emscripten_websocket_set_onmessage_callback(socket->handle, nullptr, nullptr);
            emscripten_websocket_set_onerror_callback(socket->handle, nullptr, nullptr);
            emscripten_websocket_set_onclose_callback(socket->handle, nullptr, nullptr);
            emscripten_websocket_close(socket->handle, 1000, nullptr);
            emscripten_websocket_delete(socket->handle);
        });
    }
}

void Connection::write(uint8* buffer, size_t size)
{
    if (!m_connected || !size)
        return;
    auto socket = m_browserSocket;
    if (size > SEND_BUFFER_SIZE) {
        handleError(asio::error::message_size);
        return;
    }
    bool sent = false;
    onBrowserThread([&] {
        size_t pending = 0;
        const auto handle = socket->handle;
        if (emscripten_websocket_get_buffered_amount(handle, &pending) == EMSCRIPTEN_RESULT_SUCCESS &&
            pending <= SEND_BUFFER_SIZE - size)
            sent = emscripten_websocket_send_binary(handle, buffer, size) == EMSCRIPTEN_RESULT_SUCCESS;
    });
    // Report on the next poll so a transport error cannot re-enter a Lua send.
    if (!sent) {
        std::lock_guard lock(socket->mutex);
        if (!socket->error)
            socket->error = asio::error::no_buffer_space;
    }
}

void Connection::read(uint32 bytes, const RecvCallback& callback)
{
    if (!m_connected)
        return;
    m_recvCallback = callback;
    m_readSize = bytes;
    m_readDelimiter.clear();
    m_deadline = std::chrono::steady_clock::now() + std::chrono::seconds(READ_TIMEOUT);
}

void Connection::read_until(const std::string& delimiter, const RecvCallback& callback)
{
    read(0, callback);
    m_readDelimiter = delimiter;
}

void Connection::read_some(const RecvCallback& callback) { read(0, callback); }

void Connection::pollBrowserSocket()
{
    const auto socket = m_browserSocket;
    if (!socket)
        return;
    boost::system::error_code error;
    bool opened = false;
    std::vector<uint8> next;
    {
        std::lock_guard lock(socket->mutex);
        next.swap(socket->incoming);
        opened = socket->opened;
        error = socket->error;
    }
    if (next.size() > RECV_BUFFER_SIZE - m_browserInput.size()) {
        handleError(asio::error::message_size);
        return;
    }
    m_browserInput.insert(m_browserInput.end(), next.begin(), next.end());

    if (m_connecting && opened) {
        m_connecting = false;
        m_connected = true;
        m_activityTimer.restart();
        auto connected = std::move(m_connectCallback);
        if (connected)
            connected();
    }

    size_t consumed = 0;
    while (m_browserSocket == socket && m_recvCallback && consumed < m_browserInput.size()) {
        const auto first = m_browserInput.begin() + consumed;
        const auto end = m_browserInput.end();
        size_t size = m_readSize ? m_readSize : end - first;
        if (!m_readDelimiter.empty()) {
            const auto found = std::search(first, end, m_readDelimiter.begin(), m_readDelimiter.end(),
                [](uint8 byte, char value) { return byte == static_cast<uint8>(value); });
            if (found == end)
                break;
            size = found - first + m_readDelimiter.size();
        }
        if (size > static_cast<size_t>(end - first))
            break;
        auto callback = std::move(m_recvCallback);
        m_activityTimer.restart();
        consumed += size;
        callback(&*first, size);
    }
    if (m_browserSocket != socket)
        return;
    m_browserInput.erase(m_browserInput.begin(), m_browserInput.begin() + consumed);
    if (error)
        handleError(error);
    else if ((m_connecting || m_recvCallback) && std::chrono::steady_clock::now() > m_deadline)
        handleError(asio::error::timed_out);
}

void Connection::handleError(const boost::system::error_code& error)
{
    const auto socket = m_browserSocket;
    m_error = error;
    auto callback = m_errorCallback;
    if (callback)
        callback(error);
    if (m_browserSocket == socket)
        close();
}

int Connection::getIp() { return 0; }
