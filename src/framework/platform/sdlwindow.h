#ifndef ROOKHAVEN_SDL_WINDOW_H
#define ROOKHAVEN_SDL_WINDOW_H

#include "platformwindow.h"
#include <SDL.h>

void setBrowserLoginField(int index, const Rect& rect, const Size& rootSize, const std::string& value);
void setBrowserLoginVisible(bool visible);
void setBrowserAccountCreation(bool visible, bool busy, bool allowed, const std::string& message, bool error);
bool isTouchBrowser();
void setBrowserGameControls(bool visible, const std::string& drawer, const std::string& action);
void setBrowserVitals(double health, double maxHealth, double mana, double maxMana);

class SDLWindow final : public PlatformWindow {
public:
    void init() override;
    void terminate() override;
    void move(const Point& pos) override;
    void resize(const Size& size) override;
    void show() override;
    void hide() override;
    void minimize() override;
    void maximize() override;
    void poll() override;
    void swapBuffers() override;
    void showMouse() override;
    void hideMouse() override;
    void setMouseCursor(int cursorId) override;
    void restoreMouseCursor() override;
    void setTitle(const std::string& title) override;
    void setMinimumSize(const Size& minimumSize) override;
    void setFullscreen(bool fullscreen) override;
    void setVerticalSync(bool enable) override;
    void setIcon(const std::string&) override {}
    void setClipboardText(const std::string& text) override;
    std::string getClipboardText() override;
    Size getDisplaySize() override;
    std::string getPlatformType() override { return "WASM"; }
    void displayFatalError(const std::string& message) override;
    void handleTextInput(std::string text) override;

protected:
    int internalLoadMouseCursor(const ImagePtr& image, const Point& hotSpot) override;

private:
    void updateSize();
    void dispatchMouse(Fw::InputEventType type, Point position,
                       Fw::MouseButton button = Fw::MouseNoButton,
                       Fw::MouseWheelDirection wheel = Fw::MouseNoWheel);
    SDL_Window* m_window = nullptr;
    SDL_GLContext m_context = nullptr;
    std::vector<SDL_Cursor*> m_cursors;
};
#endif
