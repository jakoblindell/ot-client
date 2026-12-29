/*
 * Copyright (c) 2010-2014 OTClient <https://github.com/edubart/otclient>
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to deal
 * in the Software without restriction, including without limitation the rights
 * to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in
 * all copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
 * THE SOFTWARE.
 */

#pragma once

#ifdef __EMSCRIPTEN__

#include <array>
#include <atomic>
#include "platformwindow.h"
#include <emscripten/emscripten.h>
#include <emscripten/html5.h>
#include <emscripten/websocket.h>

class BrowserWindow : public PlatformWindow
{
    void internalInitGL();


public:
    BrowserWindow();

    void init() override;
    void terminate() override;

    void move(const Point& pos) override;
    void resize(const Size& size) override;
    void show() override;
    void hide() override;
    void maximize() override;
    void poll() override;
    void swapBuffers() override;
    void showMouse() override;
    void hideMouse() override;

    void setMouseCursor(int cursorId) override;
    void restoreMouseCursor() override;
    int loadMouseCursor(const std::string& file, const Point& hotSpot) override;

    void setTitle(const std::string_view title) override;
    void setMinimumSize(const Size& minimumSize) override;
    void setFullscreen(bool fullscreen) override;
    void setVerticalSync(bool enable) override;
    void setIcon(const std::string& iconFile) override;
    void setClipboardText(const std::string_view text) override;
    // the browser pasted (no text: it did not paste)
    void paste(const std::optional<std::string>& text);
    void setRunning(bool running) { m_running = running; }

    void handleResizeCallback(const EmscriptenUiEvent* event);
    float getPixelRatio() override { return m_pixelRatio; }
    float getDevicePixelRatio() override { return m_devicePixelRatio; }
    void setMaxPixelRatio(float ratio) override;
    void handleMouseCallback(int eventType, const EmscriptenMouseEvent* event);
    void handleMouseWheelCallback(const EmscriptenWheelEvent* event);
    void handleMouseMotionCallback(const EmscriptenMouseEvent* event);
    void handleKeyboardCallback(int eventType, const EmscriptenKeyboardEvent* event);
    void handleFocusCallback(int eventType, const EmscriptenFocusEvent* event);
    void handleTouchCallback(int eventType, const EmscriptenTouchEvent* event);

    Size getDisplaySize() override;
    std::string getClipboardText() override;
    std::string getPlatformType() override;

protected:
    int internalLoadMouseCursor(const ImagePtr& image, const Point& hotSpot) override;
private:
    void touchStart(int64_t id, const Point& pos);
    void touchMove(int64_t id, const Point& pos);
    void touchEnd(int64_t id, const Point& pos, bool cancelled);
    void sendMouseEvent(Fw::InputEventType type, Fw::MouseButton button, const Point& pos);

    struct Touch
    {
        Point start;
        ticks_t startTime;
        bool moved = false;
        bool onControl = false;
    };

    bool m_running;
    // Canvas pixels per CSS pixel: the device's ratio, at most m_maxPixelRatio
    float m_pixelRatio = 1.f;
    float m_maxPixelRatio = 1.f;
    // the page's devicePixelRatio (read where the canvas is sized)
    float m_devicePixelRatio = 1.f;
    // set from Lua's thread; the window's own thread (poll) applies it
    std::atomic<float> m_wantedMaxPixelRatio{ 1.f };
    std::atomic<bool> m_pixelRatioChanged{ false };
    // The GL context lost / back (ot-client#142): set by the canvas's events,
    // handled in poll()
    enum : int32_t { GL_CONTEXT_LOST = 1, GL_CONTEXT_RESTORED = 2 };
    std::atomic<int32_t> m_glContextEvents{ 0 };
    // For the page (browser/shell.html), which watches whether the game still
    // draws when the player comes back to it (ot-client#292): the number of
    // pictures drawn, and whether the graphics are there (0), lost (1) or
    // being made again (2)
    std::array<std::atomic<int32_t>, 2> m_pictures{};
    // the screen changed size while the context was lost
    bool m_canvasSizePending = false;
    void applyCanvasSize(bool force);
    std::unordered_map<int64_t, Touch> m_touches;
    // The finger that acts as the mouse (fingers on touch controls do not)
    int64_t m_mouseTouchId = -1;
    std::vector<std::pair<char const*, Fw::Key>> web_keymap;
    // (set and read on several threads)
    std::mutex m_clipboardMutex;
    std::string m_clipboardText;
    // Cmd is the shortcut key, as Ctrl is elsewhere (Mac, iPad)
    bool m_appleKeyboard = false;
    std::vector<std::string> m_cursors;
};

extern BrowserWindow& g_browserWindow;

#endif
