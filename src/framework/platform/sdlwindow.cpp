#ifdef __EMSCRIPTEN__

#include "sdlwindow.h"

#include <framework/core/eventdispatcher.h>
#include <framework/core/logger.h>
#include <framework/graphics/image.h>
#include <framework/luaengine/luainterface.h>
#include <emscripten.h>
#include <memory>

namespace {
Uint32 pasteEvent = static_cast<Uint32>(-1);
}

extern "C" EMSCRIPTEN_KEEPALIVE void rookhavenPaste(const char* text)
{
    if (pasteEvent == static_cast<Uint32>(-1))
        return;
    // Queue clipboard text with SDL input so an earlier Ctrl+A is processed
    // before inserting the paste, even if both arrive in the same frame.
    auto content = std::make_unique<std::string>(text);
    SDL_Event event{};
    event.type = pasteEvent;
    event.user.data1 = content.get();
    if (SDL_PushEvent(&event) == 1)
        content.release();
}

void setBrowserLoginField(int index, const Rect& rect, const Size& rootSize, const std::string& value)
{
    if (rootSize.isEmpty())
        return;
    MAIN_THREAD_EM_ASM({
        window.rookhavenSetLoginField($0, $1, $2, $3, $4, UTF8ToString($5));
    }, index, double(rect.x()) / rootSize.width(), double(rect.y()) / rootSize.height(),
       double(rect.width()) / rootSize.width(), double(rect.height()) / rootSize.height(), value.c_str());
}

void setBrowserLoginVisible(bool visible)
{
    MAIN_THREAD_EM_ASM({ window.rookhavenSetLoginVisible($0 !== 0); }, static_cast<int>(visible));
}

void setBrowserAccountCreation(bool visible, bool busy, bool allowed, const std::string& message, bool error)
{
    MAIN_THREAD_EM_ASM({
        window.rookhavenSetAccountCreation($0 !== 0, $1 !== 0, $2 !== 0, UTF8ToString($3), $4 !== 0);
    }, static_cast<int>(visible), static_cast<int>(busy), static_cast<int>(allowed), message.c_str(), static_cast<int>(error));
}

extern "C" EMSCRIPTEN_KEEPALIVE void rookhavenAccountCreation(const char* action, const char* data)
{
    g_dispatcher.addEvent([command = std::string(action), payload = std::string(data)] {
        g_lua.callGlobalField("AccountServicesUI", "onBrowserAccountCreation", command, payload);
    });
}

bool isTouchBrowser()
{
    return MAIN_THREAD_EM_ASM_INT({ return window.rookhavenIsMobileBrowser === true; });
}

void setBrowserGameControls(bool visible, const std::string& drawer, const std::string& action)
{
    MAIN_THREAD_EM_ASM({
        window.rookhavenSetGameControls($0 !== 0, UTF8ToString($1), UTF8ToString($2));
    }, static_cast<int>(visible), drawer.c_str(), action.c_str());
}

void setBrowserVitals(double health, double maxHealth, double mana, double maxMana)
{
    MAIN_THREAD_EM_ASM({ window.rookhavenSetVitals($0, $1, $2, $3); }, health, maxHealth, mana, maxMana);
}

extern "C" EMSCRIPTEN_KEEPALIVE void rookhavenGameControl(const char* command, const char* text)
{
    g_dispatcher.addEvent([action = std::string(command), value = std::string(text)] {
        g_lua.callGlobalField("_G", "rookhavenTouchControl", action, value);
    });
}

extern "C" EMSCRIPTEN_KEEPALIVE void rookhavenLoginInput(int index, const char* text)
{
    g_dispatcher.addEvent([index, value = std::string(text)] {
        g_lua.callGlobalField("EnterGame", "setBrowserLoginText", index, value);
    });
}

namespace {
Fw::Key translateKey(SDL_Keycode key)
{
    if (key >= SDLK_a && key <= SDLK_z)
        return static_cast<Fw::Key>(Fw::KeyA + key - SDLK_a);
    if (key >= SDLK_0 && key <= SDLK_9)
        return static_cast<Fw::Key>(Fw::Key0 + key - SDLK_0);
    if (key >= SDLK_KP_1 && key <= SDLK_KP_9)
        return static_cast<Fw::Key>(Fw::KeyNumpad1 + key - SDLK_KP_1);
    switch (key) {
        case SDLK_KP_0: return Fw::KeyNumpad0;
        case SDLK_ESCAPE: return Fw::KeyEscape;
        case SDLK_TAB: return Fw::KeyTab;
        case SDLK_BACKSPACE: return Fw::KeyBackspace;
        case SDLK_RETURN: case SDLK_KP_ENTER: return Fw::KeyEnter;
        case SDLK_INSERT: return Fw::KeyInsert;
        case SDLK_DELETE: return Fw::KeyDelete;
        case SDLK_HOME: return Fw::KeyHome;
        case SDLK_END: return Fw::KeyEnd;
        case SDLK_PAGEUP: return Fw::KeyPageUp;
        case SDLK_PAGEDOWN: return Fw::KeyPageDown;
        case SDLK_UP: return Fw::KeyUp;
        case SDLK_DOWN: return Fw::KeyDown;
        case SDLK_LEFT: return Fw::KeyLeft;
        case SDLK_RIGHT: return Fw::KeyRight;
        case SDLK_LCTRL: case SDLK_RCTRL: return Fw::KeyCtrl;
        case SDLK_LSHIFT: case SDLK_RSHIFT: return Fw::KeyShift;
        case SDLK_LALT: case SDLK_RALT: return Fw::KeyAlt;
        case SDLK_LGUI: case SDLK_RGUI: return Fw::KeyMeta;
        case SDLK_KP_MULTIPLY: return Fw::KeyAsterisk;
        case SDLK_KP_PLUS: return Fw::KeyPlus;
        case SDLK_KP_MINUS: return Fw::KeyMinus;
        case SDLK_KP_PERIOD: return Fw::KeyPeriod;
        case SDLK_KP_DIVIDE: return Fw::KeySlash;
        case SDLK_NUMLOCKCLEAR: return Fw::KeyNumLock;
        case SDLK_SCROLLLOCK: return Fw::KeyScrollLock;
        case SDLK_CAPSLOCK: return Fw::KeyCapsLock;
        case SDLK_PAUSE: return Fw::KeyPause;
        case SDLK_PRINTSCREEN: return Fw::KeyPrintScreen;
        default: break;
    }
    static constexpr Fw::Key functionKeys[] = {
        Fw::KeyF1, Fw::KeyF2, Fw::KeyF3, Fw::KeyF4, Fw::KeyF5, Fw::KeyF6,
        Fw::KeyF7, Fw::KeyF8, Fw::KeyF9, Fw::KeyF10, Fw::KeyF11, Fw::KeyF12
    };
    if (key >= SDLK_F1 && key <= SDLK_F12)
        return functionKeys[key - SDLK_F1];
    if (key >= SDLK_SPACE && key <= SDLK_BACKQUOTE)
        return static_cast<Fw::Key>(key);
    return Fw::KeyUnknown;
}

Fw::MouseButton translateButton(Uint8 button)
{
    switch (button) {
        case SDL_BUTTON_LEFT: return Fw::MouseLeftButton;
        case SDL_BUTTON_RIGHT: return Fw::MouseRightButton;
        case SDL_BUTTON_MIDDLE: return Fw::MouseMidButton;
        default: return Fw::MouseNoButton;
    }
}

void windowError(const char* operation)
{
    g_logger.fatal(std::string(operation) + ": " + SDL_GetError());
}
}

void SDLWindow::init()
{
    SDL_SetHint(SDL_HINT_EMSCRIPTEN_KEYBOARD_ELEMENT, "#canvas");
    // GraphicalApplication yields explicitly between frames.
    SDL_SetHint(SDL_HINT_EMSCRIPTEN_ASYNCIFY, "0");
    if (SDL_InitSubSystem(SDL_INIT_VIDEO) != 0)
        windowError("Unable to initialize browser video");
    pasteEvent = SDL_RegisterEvents(1);
    if (pasteEvent == static_cast<Uint32>(-1))
        windowError("Unable to register browser clipboard input");

    SDL_GL_SetAttribute(SDL_GL_CONTEXT_PROFILE_MASK, SDL_GL_CONTEXT_PROFILE_ES);
    SDL_GL_SetAttribute(SDL_GL_CONTEXT_MAJOR_VERSION, 3);
    SDL_GL_SetAttribute(SDL_GL_CONTEXT_MINOR_VERSION, 0);
    SDL_GL_SetAttribute(SDL_GL_DOUBLEBUFFER, 1);
    m_minimumSize = Size(640, 480);
    m_window = SDL_CreateWindow("Rookhaven", SDL_WINDOWPOS_UNDEFINED, SDL_WINDOWPOS_UNDEFINED,
                                1024, 768, SDL_WINDOW_OPENGL | SDL_WINDOW_RESIZABLE);
    if (!m_window)
        windowError("Unable to create the game canvas");
    m_context = SDL_GL_CreateContext(m_window);
    if (!m_context)
        windowError("WebGL 2 is unavailable");

    m_created = true;
    updateSize();
    setMinimumSize(m_minimumSize);
    SDL_StartTextInput();
}

void SDLWindow::terminate()
{
    SDL_StopTextInput();
    if (pasteEvent != static_cast<Uint32>(-1)) {
        SDL_Event event;
        while (SDL_PeepEvents(&event, 1, SDL_GETEVENT, pasteEvent, pasteEvent) == 1)
            delete static_cast<std::string*>(event.user.data1);
        pasteEvent = static_cast<Uint32>(-1);
    }
    restoreMouseCursor();
    for (auto* cursor : m_cursors)
        SDL_FreeCursor(cursor);
    m_cursors.clear();
    if (m_context)
        SDL_GL_DeleteContext(m_context);
    if (m_window)
        SDL_DestroyWindow(m_window);
    m_context = nullptr;
    m_window = nullptr;
    m_created = false;
    m_visible = false;
    SDL_QuitSubSystem(SDL_INIT_VIDEO);
}

void SDLWindow::poll()
{
    SDL_Event event;
    while (SDL_PollEvent(&event)) {
        if (event.type == pasteEvent) {
            std::unique_ptr<std::string> content(static_cast<std::string*>(event.user.data1));
            handleTextInput(std::move(*content));
            continue;
        }
        switch (event.type) {
            case SDL_QUIT:
                g_dispatcher.addEvent([this] {
                    if (m_onClose)
                        m_onClose();
                });
                break;
            case SDL_WINDOWEVENT:
                if (event.window.event == SDL_WINDOWEVENT_SIZE_CHANGED) {
                    updateSize();
                } else if (event.window.event == SDL_WINDOWEVENT_FOCUS_LOST) {
                    m_focused = false;
                    releaseAllKeys();
                } else if (event.window.event == SDL_WINDOWEVENT_FOCUS_GAINED) {
                    m_focused = true;
                }
                break;
            case SDL_KEYDOWN:
                if (!event.key.repeat)
                    processKeyDown(translateKey(event.key.keysym.sym));
                break;
            case SDL_KEYUP:
                processKeyUp(translateKey(event.key.keysym.sym));
                break;
            case SDL_TEXTINPUT:
                handleTextInput(event.text.text);
                break;
            case SDL_MOUSEMOTION:
                dispatchMouse(Fw::MouseMoveInputEvent, Point(event.motion.x, event.motion.y));
                break;
            case SDL_MOUSEBUTTONDOWN:
            case SDL_MOUSEBUTTONUP: {
                const auto button = translateButton(event.button.button);
                if (button != Fw::MouseNoButton)
                    dispatchMouse(event.type == SDL_MOUSEBUTTONDOWN ? Fw::MousePressInputEvent : Fw::MouseReleaseInputEvent,
                                  Point(event.button.x, event.button.y), button);
                break;
            }
            case SDL_MOUSEWHEEL: {
                const int delta = event.wheel.direction == SDL_MOUSEWHEEL_FLIPPED ? -event.wheel.y : event.wheel.y;
                if (delta != 0) {
                    int x, y;
                    SDL_GetMouseState(&x, &y);
                    dispatchMouse(Fw::MouseWheelInputEvent, Point(x, y), Fw::MouseNoButton,
                                  delta > 0 ? Fw::MouseWheelUp : Fw::MouseWheelDown);
                }
                break;
            }
            default: break;
        }
    }
    fireKeysPress();
}

void SDLWindow::dispatchMouse(Fw::InputEventType type, Point position,
                              Fw::MouseButton button, Fw::MouseWheelDirection wheel)
{
    g_dispatcher.addEvent([this, type, position, button, wheel] {
        m_inputEvent.reset(type);
        m_inputEvent.mouseMoved = position - m_inputEvent.mousePos;
        m_inputEvent.mousePos = position;
        m_inputEvent.mouseButton = button;
        m_inputEvent.wheelDirection = wheel;
        if (button != Fw::MouseNoButton)
            m_mouseButtonStates[button] = type == Fw::MousePressInputEvent;
        if (m_onInputEvent)
            m_onInputEvent(m_inputEvent);
    });
}

void SDLWindow::handleTextInput(std::string text)
{
    if (text.empty())
        return;
    g_dispatcher.addEvent([this, text = std::move(text)] {
        m_inputEvent.reset(Fw::KeyTextInputEvent);
        m_inputEvent.keyText = text;
        if (m_onInputEvent)
            m_onInputEvent(m_inputEvent);
    });
}

void SDLWindow::updateSize()
{
    int width, height;
    SDL_GetWindowSize(m_window, &width, &height);
    if (width <= 0 || height <= 0 || m_size == Size(width, height))
        return;
    m_size = Size(width, height);
    updateUnmaximizedCoords();
    if (m_onResize)
        m_onResize(m_size);
}

void SDLWindow::move(const Point&) {}
void SDLWindow::resize(const Size& size) { SDL_SetWindowSize(m_window, size.width(), size.height()); }
void SDLWindow::show() { SDL_ShowWindow(m_window); m_visible = true; }
void SDLWindow::hide() { SDL_HideWindow(m_window); m_visible = false; }
void SDLWindow::minimize() {}
void SDLWindow::maximize() { SDL_MaximizeWindow(m_window); }
void SDLWindow::swapBuffers() { SDL_GL_SwapWindow(m_window); }
void SDLWindow::showMouse() { SDL_ShowCursor(SDL_ENABLE); }
void SDLWindow::hideMouse() { SDL_ShowCursor(SDL_DISABLE); }
int SDLWindow::internalLoadMouseCursor(const ImagePtr& image, const Point& hotSpot)
{
    const int bytesPerPixel = image->getBpp();
    if (bytesPerPixel != 3 && bytesPerPixel != 4)
        return -1;
    const Uint32 format = bytesPerPixel == 4 ? SDL_PIXELFORMAT_RGBA32 : SDL_PIXELFORMAT_RGB24;
    SDL_Surface* surface = SDL_CreateRGBSurfaceWithFormatFrom(image->getPixelData(), image->getWidth(),
        image->getHeight(), bytesPerPixel * 8, image->getWidth() * bytesPerPixel, format);
    if (!surface)
        return -1;
    SDL_Cursor* cursor = SDL_CreateColorCursor(surface, hotSpot.x, hotSpot.y);
    SDL_FreeSurface(surface);
    if (!cursor)
        return -1;
    m_cursors.push_back(cursor);
    return static_cast<int>(m_cursors.size() - 1);
}
void SDLWindow::setMouseCursor(int cursorId)
{
    if (cursorId >= 0 && static_cast<size_t>(cursorId) < m_cursors.size())
        SDL_SetCursor(m_cursors[cursorId]);
}
void SDLWindow::restoreMouseCursor() { SDL_SetCursor(SDL_GetDefaultCursor()); }
void SDLWindow::setTitle(const std::string& title) { SDL_SetWindowTitle(m_window, title.c_str()); }
void SDLWindow::setMinimumSize(const Size& size)
{
    m_minimumSize = size;
    SDL_SetWindowMinimumSize(m_window, size.width(), size.height());
}
void SDLWindow::setFullscreen(bool fullscreen)
{
    if (SDL_SetWindowFullscreen(m_window, fullscreen ? SDL_WINDOW_FULLSCREEN_DESKTOP : 0) == 0)
        m_fullscreen = fullscreen;
}
void SDLWindow::setVerticalSync(bool enable) { m_verticalSync = SDL_GL_SetSwapInterval(enable ? 1 : 0) == 0 && enable; }
Size SDLWindow::getDisplaySize()
{
    SDL_DisplayMode display;
    if (SDL_GetCurrentDisplayMode(0, &display) == 0)
        return Size(display.w, display.h);
    return m_size;
}
void SDLWindow::setClipboardText(const std::string& text)
{
    if (SDL_SetClipboardText(text.c_str()) != 0)
        g_logger.warning("Browser clipboard is unavailable.");
}
std::string SDLWindow::getClipboardText()
{
    char* text = SDL_GetClipboardText();
    if (!text)
        return {};
    std::string result(text);
    SDL_free(text);
    return result;
}
void SDLWindow::displayFatalError(const std::string& message)
{
    MAIN_THREAD_EM_ASM({
        const status = document.getElementById('status');
        if (status) {
            status.hidden = false;
            status.textContent = UTF8ToString($0);
        }
    }, message.c_str());
}

#endif
