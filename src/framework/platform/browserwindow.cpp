/*
 * Copyright (c) 2024 OTArchive <https://otarchive.com>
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

#ifdef __EMSCRIPTEN__

#include <framework/core/application.h>
#include "browserwindow.h"
#include <framework/core/clock.h>
#include <framework/graphics/graphics.h>
#include <framework/core/eventdispatcher.h>
#include <framework/core/resourcemanager.h>
#include <framework/util/crypt.h>
#include "framework/core/graphicalapplication.h"
#include <framework/ui/uimanager.h>
#include <framework/stdext/string.h>

BrowserWindow& g_browserWindow = (BrowserWindow&)g_window;

stdext::map<char, Fw::Key> m_keyMapStr;
EmscriptenWebGLContextAttributes attr;

BrowserWindow::BrowserWindow() {
    m_minimumSize = Size(600, 480);
    m_size = Size(1280, 720);
    m_running = false;
    web_keymap.push_back({ "Backspace", Fw::KeyBackspace });
    web_keymap.push_back({ "Tab", Fw::KeyTab });
    web_keymap.push_back({ "Enter", Fw::KeyEnter });
    web_keymap.push_back({ "ShiftLeft", Fw::KeyShift });
    web_keymap.push_back({ "ShiftRight", Fw::KeyShift });
    web_keymap.push_back({ "ControlLeft", Fw::KeyCtrl });
    web_keymap.push_back({ "ControlRight", Fw::KeyCtrl });
    web_keymap.push_back({ "AltLeft", Fw::KeyAlt });
    web_keymap.push_back({ "AltRight", Fw::KeyAlt });
    web_keymap.push_back({ "Pause", Fw::KeyPause });
    web_keymap.push_back({ "CapsLock", Fw::KeyCapsLock });
    web_keymap.push_back({ "Escape", Fw::KeyEscape });
    web_keymap.push_back({ "Space", Fw::KeySpace });
    web_keymap.push_back({ "PageUp", Fw::KeyPageUp });
    web_keymap.push_back({ "PageDown", Fw::KeyPageDown });
    web_keymap.push_back({ "End", Fw::KeyEnd });
    web_keymap.push_back({ "Home", Fw::KeyHome });
    web_keymap.push_back({ "ArrowLeft", Fw::KeyLeft });
    web_keymap.push_back({ "ArrowUp", Fw::KeyUp });
    web_keymap.push_back({ "ArrowRight", Fw::KeyRight });
    web_keymap.push_back({ "ArrowDown", Fw::KeyDown });
    web_keymap.push_back({ "PrintScreen", Fw::KeyPrintScreen });
    web_keymap.push_back({ "Insert", Fw::KeyInsert });
    web_keymap.push_back({ "Delete", Fw::KeyDelete });
    web_keymap.push_back({ "Digit0", Fw::Key0 });
    web_keymap.push_back({ "Digit1", Fw::Key1 });
    web_keymap.push_back({ "Digit2", Fw::Key2 });
    web_keymap.push_back({ "Digit3", Fw::Key3 });
    web_keymap.push_back({ "Digit4", Fw::Key4 });
    web_keymap.push_back({ "Digit5", Fw::Key5 });
    web_keymap.push_back({ "Digit6", Fw::Key6 });
    web_keymap.push_back({ "Digit7", Fw::Key7 });
    web_keymap.push_back({ "Digit8", Fw::Key8 });
    web_keymap.push_back({ "Digit9", Fw::Key9 });
    web_keymap.push_back({ "KeyA", Fw::KeyA });
    web_keymap.push_back({ "KeyB", Fw::KeyB });
    web_keymap.push_back({ "KeyC", Fw::KeyC });
    web_keymap.push_back({ "KeyD", Fw::KeyD });
    web_keymap.push_back({ "KeyE", Fw::KeyE });
    web_keymap.push_back({ "KeyF", Fw::KeyF });
    web_keymap.push_back({ "KeyG", Fw::KeyG });
    web_keymap.push_back({ "KeyH", Fw::KeyH });
    web_keymap.push_back({ "KeyI", Fw::KeyI });
    web_keymap.push_back({ "KeyJ", Fw::KeyJ });
    web_keymap.push_back({ "KeyK", Fw::KeyK });
    web_keymap.push_back({ "KeyL", Fw::KeyL });
    web_keymap.push_back({ "KeyM", Fw::KeyM });
    web_keymap.push_back({ "KeyN", Fw::KeyN });
    web_keymap.push_back({ "KeyO", Fw::KeyO });
    web_keymap.push_back({ "KeyP", Fw::KeyP });
    web_keymap.push_back({ "KeyQ", Fw::KeyQ });
    web_keymap.push_back({ "KeyR", Fw::KeyR });
    web_keymap.push_back({ "KeyS", Fw::KeyS });
    web_keymap.push_back({ "KeyT", Fw::KeyT });
    web_keymap.push_back({ "KeyU", Fw::KeyU });
    web_keymap.push_back({ "KeyV", Fw::KeyV });
    web_keymap.push_back({ "KeyW", Fw::KeyW });
    web_keymap.push_back({ "KeyX", Fw::KeyX });
    web_keymap.push_back({ "KeyY", Fw::KeyY });
    web_keymap.push_back({ "KeyZ", Fw::KeyZ });
    web_keymap.push_back({ "MetaLeft", Fw::KeyMeta });
    web_keymap.push_back({ "MetaRight", Fw::KeyMeta });
    web_keymap.push_back({ "Numpad1", Fw::KeyNumpad1 });
    web_keymap.push_back({ "Numpad2", Fw::KeyNumpad2 });
    web_keymap.push_back({ "Numpad3", Fw::KeyNumpad3 });
    web_keymap.push_back({ "Numpad4", Fw::KeyNumpad4 });
    web_keymap.push_back({ "Numpad5", Fw::KeyNumpad5 });
    web_keymap.push_back({ "Numpad6", Fw::KeyNumpad6 });
    web_keymap.push_back({ "Numpad7", Fw::KeyNumpad7 });
    web_keymap.push_back({ "Numpad8", Fw::KeyNumpad8 });
    web_keymap.push_back({ "Numpad9", Fw::KeyNumpad9 });
    web_keymap.push_back({ "Numpad0", Fw::KeyNumpad0 });
    web_keymap.push_back({ "NumpadMultiply", Fw::KeyAsterisk });
    web_keymap.push_back({ "NumpadAdd", Fw::KeyPlus });
    web_keymap.push_back({ "NumpadSubtract", Fw::KeyMinus });
    web_keymap.push_back({ "NumpadDecimal", Fw::KeyPeriod });
    web_keymap.push_back({ "NumpadDivide", Fw::KeySlash });
    web_keymap.push_back({ "NumpadEnter", Fw::KeyEnter });
    web_keymap.push_back({ "F1", Fw::KeyF1 });
    web_keymap.push_back({ "F2", Fw::KeyF2 });
    web_keymap.push_back({ "F3", Fw::KeyF3 });
    web_keymap.push_back({ "F4", Fw::KeyF4 });
    web_keymap.push_back({ "F5", Fw::KeyF5 });
    web_keymap.push_back({ "F6", Fw::KeyF6 });
    web_keymap.push_back({ "F7", Fw::KeyF7 });
    web_keymap.push_back({ "F8", Fw::KeyF8 });
    web_keymap.push_back({ "F9", Fw::KeyF9 });
    web_keymap.push_back({ "F10", Fw::KeyF10 });
    web_keymap.push_back({ "F11", Fw::KeyF11 });
    web_keymap.push_back({ "F12", Fw::KeyF12 });
    web_keymap.push_back({ "NumLock", Fw::KeyNumLock });
    web_keymap.push_back({ "ScrollLock", Fw::KeyScrollLock });
    web_keymap.push_back({ "Semicolon", Fw::KeySemicolon });
    web_keymap.push_back({ "Equal", Fw::KeyEqual });
    web_keymap.push_back({ "Comma", Fw::KeyComma });
    web_keymap.push_back({ "Minus", Fw::KeyMinus });
    web_keymap.push_back({ "Period", Fw::KeyPeriod });
    web_keymap.push_back({ "Slash", Fw::KeySlash });
    web_keymap.push_back({ "Backquote", Fw::KeyGrave });
    web_keymap.push_back({ "BracketLeft", Fw::KeyLeftBracket });
    web_keymap.push_back({ "Backslash", Fw::KeyBackslash });
    web_keymap.push_back({ "BracketRight", Fw::KeyRightBracket });
    web_keymap.push_back({ "Quote", Fw::KeyQuote });
    web_keymap.push_back({ 0, Fw::KeyUnknown });
}

void BrowserWindow::terminate() {
    emscripten_set_mouseup_callback("#canvas", this, EM_TRUE, nullptr);
    emscripten_set_mousedown_callback("#canvas", this, EM_TRUE, nullptr);
    emscripten_set_wheel_callback("#canvas", this, EM_TRUE, nullptr);
    emscripten_set_mousemove_callback("#canvas", this, EM_TRUE, nullptr);
    emscripten_set_keydown_callback("#canvas", this, EM_TRUE, nullptr);
    emscripten_set_keyup_callback("#canvas", this, EM_TRUE, nullptr);
    emscripten_set_keypress_callback("#canvas", this, EM_TRUE, nullptr);
    emscripten_set_resize_callback(EMSCRIPTEN_EVENT_TARGET_WINDOW, this, EM_TRUE, nullptr);
    emscripten_set_focus_callback(EMSCRIPTEN_EVENT_TARGET_WINDOW, this, EM_TRUE, nullptr);
    emscripten_set_blur_callback(EMSCRIPTEN_EVENT_TARGET_WINDOW, this, EM_TRUE, nullptr);
    emscripten_set_touchend_callback("#canvas", this, EM_TRUE, nullptr);
    emscripten_set_touchstart_callback("#canvas", this, EM_TRUE, nullptr);
    emscripten_set_touchmove_callback("#canvas", this, EM_TRUE, nullptr);
    emscripten_set_touchcancel_callback("#canvas", this, EM_TRUE, nullptr);
    EMSCRIPTEN_WEBGL_CONTEXT_HANDLE ctx = emscripten_webgl_get_current_context();
    emscripten_webgl_destroy_context(ctx);

    m_visible = false;
    m_running = false;
}

// The canvas in screen pixels: its CSS size times the pixel ratio (the
// device's, capped by the Sharpness setting; ot-client#66)
static float wantedPixelRatio(float device, float maxRatio) {
    return std::max(1.f, std::min(device, maxRatio));
}

static bool isCurrentContextLost() {
    return EM_ASM_INT({
        var context = GL.currentContext;
        return context && context.GLctx && context.GLctx.isContextLost() ? 1 : 0;
    }) == 1;
}

void BrowserWindow::applyCanvasSize(bool force) {
    // A canvas cannot be resized while its GL context is lost (Emscripten
    // reads the context's viewport): done when the context is back.
    // A phone loses it and resizes the page at the same moment, coming back
    // to it: the context itself is asked, poll() may not know yet
    // (ot-client#270).
    if (g_graphics.isContextLost() || isCurrentContextLost()) {
        m_canvasSizePending = true;
        return;
    }
    double w, h;
    emscripten_get_element_css_size("#canvas", &w, &h);
    m_devicePixelRatio = std::max(1.f, static_cast<float>(emscripten_get_device_pixel_ratio()));
    const float ratio = wantedPixelRatio(m_devicePixelRatio, m_maxPixelRatio);
    const Size size(static_cast<int>(w * ratio + 0.5), static_cast<int>(h * ratio + 0.5));
    if (!force && size == m_size && ratio == m_pixelRatio)
        return;
    // keep the HUD scale: the density follows the pixel ratio
    if (ratio != m_pixelRatio) {
        const float hudScale = m_displayDensity / m_pixelRatio;
        m_pixelRatio = ratio;
        m_displayDensity = hudScale * ratio;
    }
    emscripten_set_canvas_element_size("#canvas", size.width(), size.height());
    if (m_running)
        glViewport(0, 0, size.width(), size.height());
    m_size = size;
    if (m_running && m_onResize)
        m_onResize(m_size);
}

// Called from Lua (another thread): the canvas and GL change in poll(), on
// the thread that owns the GL context
void BrowserWindow::setMaxPixelRatio(float ratio) {
    m_wantedMaxPixelRatio = std::max(1.f, ratio);
    m_pixelRatioChanged = true;
}

void BrowserWindow::internalInitGL() {
    double w, h;
    emscripten_get_element_css_size("#canvas", &w, &h);
    m_devicePixelRatio = std::max(1.f, static_cast<float>(emscripten_get_device_pixel_ratio()));
    m_size = Size(int(w * m_pixelRatio + 0.5), int(h * m_pixelRatio + 0.5));
    emscripten_set_canvas_element_size("#canvas", m_size.width(), m_size.height());


    EmscriptenWebGLContextAttributes attr;
    emscripten_webgl_init_context_attributes(&attr);
    attr.majorVersion = 2;
    attr.renderViaOffscreenBackBuffer = attr.explicitSwapControl = attr.alpha = attr.depth = attr.stencil = attr.antialias = attr.preserveDrawingBuffer = attr.failIfMajorPerformanceCaveat = 0;
    EMSCRIPTEN_WEBGL_CONTEXT_HANDLE ctx = emscripten_webgl_create_context("#canvas", &attr);
    emscripten_webgl_make_context_current(ctx);

    // The browser can lose the GL context (iOS Safari, Android Chrome: a
    // page in the background) and give it back empty (ot-client#142).
    // Cancelling "lost" lets it come back. The canvas is this thread's (an
    // OffscreenCanvas), and so are its events. Here Emscripten's own state
    // for the context is set up again; the game's graphics in poll().
    // clang-format off
    EM_ASM({
        var context = GL.currentContext;
        var canvas = context && context.GLctx && context.GLctx.canvas;
        if (!canvas || !canvas.addEventListener) {
            console.warn("No GL context events on this thread: a lost context is not restored");
            return;
        }
        var events = $0 >> 2;
        canvas.addEventListener("webglcontextlost", function (ev) {
            ev.preventDefault();
            Atomics.or(HEAP32, events, 1);
        });
        canvas.addEventListener("webglcontextrestored", function () {
            var gl = context.GLctx;
            // the old context's objects are gone: their names name nothing
            [GL.buffers, GL.programs, GL.framebuffers, GL.renderbuffers, GL.textures, GL.shaders,
             GL.vaos, GL.queries, GL.samplers, GL.transformFeedbacks, GL.syncs].forEach(function (table) {
                if (table) table.fill(null);
            });
            // enable the extensions again, new buffers for client-side vertex arrays,
            // and the new context's default state
            context.initExtensionsDone = false;
            GL.initExtensions(context);
            GL.generateTempBuffers(false, context);
            context.clientBuffers.forEach(function (buffer) {
                buffer.enabled = false;
                buffer.clientside = false;
            });
            gl.currentArrayBufferBinding = gl.currentElementArrayBufferBinding = 0;
            gl.currentPixelPackBufferBinding = gl.currentPixelUnpackBufferBinding = 0;
            GL.unpackAlignment = 4;
            GL.unpackRowLength = 0;
            Atomics.or(HEAP32, events, 2);
        });
    }, &m_glContextEvents);
    // clang-format on


    glViewport(0, 0, int(w), int(h));
}

void BrowserWindow::poll() {
    if (!g_app.isRunning())
        return;

    m_pictures[1] = g_graphics.canDraw() ? 0 : g_graphics.isContextLost() ? 1 : 2;

    if (m_pixelRatioChanged.exchange(false)) {
        m_maxPixelRatio = m_wantedMaxPixelRatio;
        applyCanvasSize(true);
    }

    // (both can come between two frames)
    if (const int32_t events = m_glContextEvents.exchange(0)) {
        if (events & GL_CONTEXT_LOST)
            g_graphics.contextLost();
        if (events & GL_CONTEXT_RESTORED) {
            g_graphics.contextRestored();
            if (m_canvasSizePending) {
                m_canvasSizePending = false;
                applyCanvasSize(true);
            }
        }
    }


    if (!m_running) {
        m_visible = true;

        emscripten_set_mouseup_callback("#canvas", this, EM_TRUE, ([](int eventType, const EmscriptenMouseEvent* event, void* userData) -> EM_BOOL {
            static_cast<BrowserWindow*>(userData)->handleMouseCallback(eventType, event);
            return EM_TRUE;
        }));
        emscripten_set_mousedown_callback("#canvas", this, EM_TRUE, ([](int eventType, const EmscriptenMouseEvent* event, void* userData) -> EM_BOOL {
            static_cast<BrowserWindow*>(userData)->handleMouseCallback(eventType, event);
            return EM_TRUE;
        }));
        emscripten_set_wheel_callback("#canvas", this, EM_TRUE, ([](int eventType, const EmscriptenWheelEvent* event, void* userData) -> EM_BOOL {
            static_cast<BrowserWindow*>(userData)->handleMouseWheelCallback(event);
            return EM_TRUE;
        }));
        emscripten_set_mousemove_callback("#canvas", this, EM_TRUE, ([](int eventType, const EmscriptenMouseEvent* event, void* userData) -> EM_BOOL {
            static_cast<BrowserWindow*>(userData)->handleMouseMotionCallback(event);
            return EM_TRUE;
        }));
        emscripten_set_keydown_callback(EMSCRIPTEN_EVENT_TARGET_WINDOW, this, EM_TRUE, ([](int eventType, const EmscriptenKeyboardEvent* event, void* userData) -> EM_BOOL {
            static_cast<BrowserWindow*>(userData)->handleKeyboardCallback(eventType, event);
            return EM_TRUE;
        }));
        emscripten_set_keyup_callback(EMSCRIPTEN_EVENT_TARGET_WINDOW, this, EM_TRUE, ([](int eventType, const EmscriptenKeyboardEvent* event, void* userData) -> EM_BOOL {
            static_cast<BrowserWindow*>(userData)->handleKeyboardCallback(eventType, event);
            return EM_TRUE;
        }));
        emscripten_set_keypress_callback(EMSCRIPTEN_EVENT_TARGET_WINDOW, this, EM_TRUE, ([](int eventType, const EmscriptenKeyboardEvent* event, void* userData) -> EM_BOOL {
            static_cast<BrowserWindow*>(userData)->handleKeyboardCallback(eventType, event);
            return EM_TRUE;
        }));
        emscripten_set_resize_callback(EMSCRIPTEN_EVENT_TARGET_WINDOW, this, EM_TRUE, ([](int eventType, const EmscriptenUiEvent* event, void* userData) -> EM_BOOL {
            static_cast<BrowserWindow*>(userData)->handleResizeCallback(event);
            return EM_TRUE;
        }));
        emscripten_set_focus_callback(EMSCRIPTEN_EVENT_TARGET_WINDOW, this, EM_TRUE, ([](int eventType, const EmscriptenFocusEvent* event, void* userData) -> EM_BOOL {
            static_cast<BrowserWindow*>(userData)->handleFocusCallback(eventType, event);
            return EM_TRUE;
        }));
        emscripten_set_blur_callback(EMSCRIPTEN_EVENT_TARGET_WINDOW, this, EM_TRUE, ([](int eventType, const EmscriptenFocusEvent* event, void* userData) -> EM_BOOL {
            static_cast<BrowserWindow*>(userData)->handleFocusCallback(eventType, event);
            return EM_TRUE;
        }));
        emscripten_set_touchend_callback("#canvas", this, EM_TRUE, ([](int eventType, const EmscriptenTouchEvent* event, void* userData) -> EM_BOOL {
            static_cast<BrowserWindow*>(userData)->handleTouchCallback(eventType, event);
            return EM_TRUE;
        }));
        emscripten_set_touchstart_callback("#canvas", this, EM_TRUE, ([](int eventType, const EmscriptenTouchEvent* event, void* userData) -> EM_BOOL {
            static_cast<BrowserWindow*>(userData)->handleTouchCallback(eventType, event);
            return EM_TRUE;
        }));
        emscripten_set_touchmove_callback("#canvas", this, EM_TRUE, ([](int eventType, const EmscriptenTouchEvent* event, void* userData) -> EM_BOOL {
            static_cast<BrowserWindow*>(userData)->handleTouchCallback(eventType, event);
            return EM_TRUE;
        }));
        emscripten_set_touchcancel_callback("#canvas", this, EM_TRUE, ([](int eventType, const EmscriptenTouchEvent* event, void* userData) -> EM_BOOL {
            static_cast<BrowserWindow*>(userData)->handleTouchCallback(eventType, event);
            return EM_TRUE;
        }));

        // clang-format off
        // The page's paste handler (browser/shell.html) hands the pasted
        // text over here; null: the browser did not paste (ot-client#146)
        MAIN_THREAD_ASYNC_EM_ASM({
            var window_ = $0;
            window.otPaste = function (text) {
                Module["ccall"]("paste_return", "number", ["string", "number"], [text, window_]);
            };
        }, this);
        // Cmd is the shortcut key on Apple keyboards (set by the page)
        m_appleKeyboard = MAIN_THREAD_EM_ASM_INT({ return window.otAppleKeyboard ? 1 : 0; }) != 0;
        // (the on-screen keyboard for touch screens is in browser/shell.html,
        // fed by UIManager::publishTextInputs, ot-client#95)
        // clang-format on

        m_onResize(m_size);
        m_running = true;
    }

    fireKeysPress();
}

extern "C" {
    // Called from javascript, on the page's thread: the window's own thread
    // pastes. No text: the browser did not paste.
    EMSCRIPTEN_KEEPALIVE inline int paste_return(char const* paste_data, void* callback_data) {
        // The browser gives UTF-8; the client's text is Latin-1 (like the
        // 7.x protocol and fonts)
        std::optional<std::string> text;
        if (paste_data)
            text = stdext::utf8_to_latin1(paste_data);
        auto* window = static_cast<BrowserWindow*>(callback_data);
        g_mainDispatcher.addEvent([window, text = std::move(text)] { window->paste(text); });
        return 1;
    }
}

// The page let the browser paste instead of sending its Ctrl+V (Cmd+V) here
// (browser/shell.html): the Ctrl+V comes now, with the pasted text in the
// clipboard. Also for a paste from the browser's own menus.
void BrowserWindow::paste(const std::optional<std::string>& text) {
    if (text) {
        std::scoped_lock lock(m_clipboardMutex);
        m_clipboardText = *text;
    }
    const int modifiers = m_inputEvent.keyboardModifiers;
    m_inputEvent.keyboardModifiers = Fw::KeyboardCtrlModifier | Fw::KeyboardPrimaryModifier;
    for (const auto type : { Fw::KeyDownInputEvent, Fw::KeyPressInputEvent, Fw::KeyUpInputEvent }) {
        m_inputEvent.reset(type);
        m_inputEvent.keyCode = Fw::KeyV;
        if (m_onInputEvent)
            m_onInputEvent(m_inputEvent);
    }
    m_inputEvent.keyboardModifiers = modifiers;
}

void BrowserWindow::handleMouseCallback(int eventType, const EmscriptenMouseEvent* mouseEvent) {
    // Every mouse event here is a real mouse, trackpad or pen: the mouse
    // events a browser makes up from a touch are dropped in shell.html, per
    // event, so touch and mouse can take turns in one session (ot-client#143).
    // 0 is a real coordinate: the left column and top row of the page, where
    // a drag pushed against the screen edge is released (ot-client#147).
    int button = mouseEvent->button;
    const Point pos(mouseEvent->clientX * m_pixelRatio / m_displayDensity, mouseEvent->clientY * m_pixelRatio / m_displayDensity);
    g_dispatcher.addEvent([this, eventType, button, pos] {
        // press where the mouse is, not where the last finger was
        if (pos != m_inputEvent.mousePos)
            sendMouseEvent(Fw::MouseMoveInputEvent, Fw::MouseNoButton, pos);
        m_inputEvent.reset();
        m_inputEvent.type = (eventType == EMSCRIPTEN_EVENT_MOUSEDOWN) ? Fw::MousePressInputEvent : Fw::MouseReleaseInputEvent;
        switch (button) {
            case 0:
                m_inputEvent.mouseButton = Fw::MouseLeftButton;
                if (eventType == EMSCRIPTEN_EVENT_MOUSEDOWN) { m_mouseButtonStates |= 1 << Fw::MouseLeftButton; } else { g_dispatcher.addEvent([this] { m_mouseButtonStates &= ~(1 << Fw::MouseLeftButton); }); }
                break;
            case 2:
                m_inputEvent.mouseButton = Fw::MouseRightButton;
                if (eventType == EMSCRIPTEN_EVENT_MOUSEDOWN) { m_mouseButtonStates |= 1 << Fw::MouseRightButton; } else { g_dispatcher.addEvent([this] { m_mouseButtonStates &= ~(1 << Fw::MouseRightButton); }); }
                break;
            case 1:
                m_inputEvent.mouseButton = Fw::MouseMidButton;
                if (eventType == EMSCRIPTEN_EVENT_MOUSEDOWN) { m_mouseButtonStates |= 1 << Fw::MouseMidButton; } else { g_dispatcher.addEvent([this] { m_mouseButtonStates &= ~(1 << Fw::MouseMidButton); }); }
                break;
            default:
                m_inputEvent.type = Fw::NoInputEvent;
                break;
        }
        if (m_inputEvent.type != Fw::NoInputEvent && m_onInputEvent)
            m_onInputEvent(m_inputEvent);
    });
}

void BrowserWindow::handleMouseWheelCallback(const EmscriptenWheelEvent* event) {
    // (anywhere on the page, like the buttons: ot-client#147)
    const bool down = event->deltaY > 0;
    g_dispatcher.addEvent([this, down] {
        m_inputEvent.reset();
        m_inputEvent.type = Fw::MouseReleaseInputEvent;
        m_inputEvent.wheelDirection = down ? Fw::MouseWheelDown : Fw::MouseWheelUp;
        m_inputEvent.type = Fw::MouseWheelInputEvent;
        m_inputEvent.mouseButton = Fw::MouseMidButton;
        if (m_inputEvent.type != Fw::NoInputEvent && m_onInputEvent)
            m_onInputEvent(m_inputEvent);
    });
}


void BrowserWindow::handleResizeCallback(const EmscriptenUiEvent* event) {
    applyCanvasSize(false);
}

void BrowserWindow::handleMouseMotionCallback(const EmscriptenMouseEvent* mouseEvent) {
    m_inputEvent.reset();
    m_inputEvent.type = Fw::MouseMoveInputEvent;
    Point newMousePos(mouseEvent->clientX * m_pixelRatio / m_displayDensity, mouseEvent->clientY * m_pixelRatio / m_displayDensity);
    m_inputEvent.mouseMoved = newMousePos - m_inputEvent.mousePos;
    m_inputEvent.mousePos = newMousePos;
    if (m_onInputEvent)
        m_onInputEvent(m_inputEvent);
}

namespace {
    // A finger moving further than this is dragging, not long pressing
    constexpr int TOUCH_DRAG_THRESHOLD = 15;
    // Holding a finger still this long and lifting it acts as a right click
    // (on touch controls too)
    constexpr ticks_t TOUCH_LONG_PRESS_MS = 500;
}

void BrowserWindow::handleTouchCallback(int eventType, const EmscriptenTouchEvent* event) {
    // The event is only valid during this callback: copy the fingers that
    // changed (started, moved or ended) before handing them to the main loop
    std::vector<std::pair<int64_t, Point>> touches;
    for (int i = 0; i < event->numTouches; ++i) {
        const auto& touch = event->touches[i];
        if (touch.isChanged)
            touches.emplace_back(touch.identifier, Point(touch.targetX * m_pixelRatio / m_displayDensity, touch.targetY * m_pixelRatio / m_displayDensity));
    }
    if (touches.empty())
        return;

    g_dispatcher.addEvent([this, eventType, touches = std::move(touches)] {
        for (const auto& [id, pos] : touches) {
            switch (eventType) {
                case EMSCRIPTEN_EVENT_TOUCHSTART: touchStart(id, pos); break;
                case EMSCRIPTEN_EVENT_TOUCHMOVE: touchMove(id, pos); break;
                case EMSCRIPTEN_EVENT_TOUCHEND: touchEnd(id, pos, false); break;
                case EMSCRIPTEN_EVENT_TOUCHCANCEL: touchEnd(id, pos, true); break;
                default: break;
            }
        }
    });
}

void BrowserWindow::touchStart(const int64_t id, const Point& pos) {
    auto& touch = m_touches[id];
    touch = { pos, g_clock.millis() };
    touch.onControl = g_ui.touchBegin(id, pos);
    if (touch.onControl)
        return;

    // Only one finger at a time acts as the mouse
    if (m_mouseTouchId != -1)
        return;

    m_mouseTouchId = id;
    sendMouseEvent(Fw::MouseMoveInputEvent, Fw::MouseNoButton, pos);
    m_mouseButtonStates |= 1 << Fw::MouseLeftButton;
    sendMouseEvent(Fw::MousePressInputEvent, Fw::MouseLeftButton, pos);
}

void BrowserWindow::touchMove(const int64_t id, const Point& pos) {
    const auto it = m_touches.find(id);
    if (it == m_touches.end())
        return;

    auto& touch = it->second;
    if ((pos - touch.start).length() > TOUCH_DRAG_THRESHOLD)
        touch.moved = true;

    if (touch.onControl)
        g_ui.touchMove(id, pos);
    else if (id == m_mouseTouchId)
        sendMouseEvent(Fw::MouseMoveInputEvent, Fw::MouseNoButton, pos);
}

void BrowserWindow::touchEnd(const int64_t id, const Point& pos, const bool cancelled) {
    const auto it = m_touches.find(id);
    if (it == m_touches.end())
        return;

    const auto touch = it->second;
    m_touches.erase(it);
    const bool longPress = !cancelled && !touch.moved && g_clock.millis() - touch.startTime >= TOUCH_LONG_PRESS_MS;

    if (touch.onControl) {
        g_ui.touchEnd(id, pos, cancelled, longPress);
        return;
    }
    if (id != m_mouseTouchId)
        return;

    m_mouseTouchId = -1;
    sendMouseEvent(Fw::MouseMoveInputEvent, Fw::MouseNoButton, pos);
    // Input events are handled on a later dispatcher cycle; keep the button
    // down until the release has been handled, as for the mouse
    g_dispatcher.addEvent([this] { m_mouseButtonStates &= ~(1 << Fw::MouseLeftButton); });

    if (cancelled || longPress) {
        // Drop the left press without clicking, so a long press only opens
        // the menu instead of also walking or using
        g_ui.cancelMousePress();
        if (longPress) {
            sendMouseEvent(Fw::MousePressInputEvent, Fw::MouseRightButton, pos);
            sendMouseEvent(Fw::MouseReleaseInputEvent, Fw::MouseRightButton, pos);
        }
        return;
    }

    sendMouseEvent(Fw::MouseReleaseInputEvent, Fw::MouseLeftButton, pos);
}

void BrowserWindow::sendMouseEvent(const Fw::InputEventType type, const Fw::MouseButton button, const Point& pos) {
    m_inputEvent.reset(type);
    m_inputEvent.mouseButton = button;
    m_inputEvent.mouseMoved = pos - m_inputEvent.mousePos;
    m_inputEvent.mousePos = pos;
    if (m_onInputEvent)
        m_onInputEvent(m_inputEvent);
}

size_t number_of_characters_in_utf8_string(const char* str) {
    if (!str) return 0;
    size_t num_chars = 0;
    while (*str) {
        if ((*str++ & 0xC0) != 0x80) ++num_chars; // Skip all continuation bytes
    }
    return num_chars;
}

bool  string_eq(const char* a, const char* b) {
    if (a == nullptr || b == nullptr) return false;
    return std::strcmp(a, b) == 0;
}

void BrowserWindow::handleKeyboardCallback(int eventType, const EmscriptenKeyboardEvent* keyboardEvent) {
    if (eventType == EMSCRIPTEN_EVENT_KEYPRESS) {
        if (m_onInputEvent && keyboardEvent->key[0] && number_of_characters_in_utf8_string(keyboardEvent->key) == 1) {
            // The key is UTF-8 ("å" is two bytes); the client's text is
            // Latin-1. Characters Latin-1 has no room for are dropped.
            const std::string text = stdext::utf8_to_latin1(keyboardEvent->key);
            if (!text.empty()) {
                m_inputEvent.reset(Fw::KeyTextInputEvent);
                m_inputEvent.keyText = text;
                m_onInputEvent(m_inputEvent);
            }
        }
    }
    if (!keyboardEvent->repeat || eventType == EMSCRIPTEN_EVENT_KEYDOWN) {
        Fw::Key keyCode = Fw::KeyUnknown;
        for (size_t i = 0; i < web_keymap.size(); i++) {
            if (string_eq(web_keymap[i].first, keyboardEvent->code)) {
                keyCode = web_keymap[i].second;
                break;
            }
        }
        // Apple keyboards: Cmd does what Ctrl does elsewhere (copy, paste,
        // the client's shortcuts; ot-client#146)
        if (m_appleKeyboard && keyCode == Fw::KeyMeta)
            keyCode = Fw::KeyCtrl;
        if (eventType == EMSCRIPTEN_EVENT_KEYDOWN) {
            processKeyDown(keyCode);
            // macOS sends no key up for a key let go while Cmd is held: such
            // a key is down for this key down only (while it is held, the
            // system repeats the key down)
            if (m_appleKeyboard && keyboardEvent->metaKey && keyCode != Fw::KeyCtrl && keyCode != Fw::KeyShift && keyCode != Fw::KeyAlt)
                processKeyUp(keyCode);
        } else if (eventType == EMSCRIPTEN_EVENT_KEYUP)
            processKeyUp(keyCode);
    }
}

void BrowserWindow::handleFocusCallback(int eventType, const EmscriptenFocusEvent* event) {
    releaseAllKeys();
    if (eventType == EMSCRIPTEN_EVENT_FOCUS) {
        m_focused = true;
    } else if (eventType == EMSCRIPTEN_EVENT_BLUR) {
        m_focused = false;
    }
}

void BrowserWindow::swapBuffers() {
    // emscripten_webgl_commit_frame(); // removed to improve performance (reduce CPU overhead)

    // the first: the page takes its "Loading..." away (browser/shell.html)
    if (m_pictures[0]++ == 0) {
        // clang-format off
        MAIN_THREAD_ASYNC_EM_ASM({
            if (window.otFirstFrame) window.otFirstFrame(new Int32Array(HEAP32.buffer, $0, 2));
        }, m_pictures.data());
        // clang-format on
    }
}

void BrowserWindow::setVerticalSync(bool enable) {
}

std::string BrowserWindow::getClipboardText() {
    std::scoped_lock lock(m_clipboardMutex);
    return m_clipboardText;
}

void BrowserWindow::setClipboardText(const std::string_view text) {
    {
        std::scoped_lock lock(m_clipboardMutex);
        m_clipboardText = std::string(text);
    }
    // Latin-1 inside the client, UTF-8 for the browser's clipboard. The page
    // writes it (browser/shell.html: Safari takes it only as part of the
    // Ctrl+C / Cmd+C key, and a refused write must not end in an error).
    const std::string content = stdext::latin1_to_utf8(text);
    // clang-format off
    MAIN_THREAD_EM_ASM({
        if (window.otCopy) window.otCopy(UTF8ToString($0));
    }, content.c_str());
    // clang-format on
}

Size BrowserWindow::getDisplaySize() {
    return m_size;
}

std::string BrowserWindow::getPlatformType() {
    return "BROWSER-WEBGL";
}

void BrowserWindow::init() {
    internalInitGL();
}

int BrowserWindow::loadMouseCursor(const std::string& file, const Point& hotSpot)
{
    const auto& path = g_resources.guessFilePath(file, "png");
    std::stringstream fin;
    g_resources.readFileStream(path, fin);
    std::string base64Image = g_crypt.base64Encode(fin.str());
    std::string cursor = "url(data:image/png;base64," + base64Image + ") " + std::to_string(hotSpot.x) + " " + std::to_string(hotSpot.y) + ", auto";

    m_cursors.push_back(cursor);
    return m_cursors.size() - 1;
}

void BrowserWindow::setMouseCursor(int cursorId) {
    if (cursorId >= (int)m_cursors.size() || cursorId < 0)
        return;
    // clang-format off
    MAIN_THREAD_ASYNC_EM_ASM({
        document.body.style.cursor = UTF8ToString($0);
    }, m_cursors[cursorId].c_str());
    // clang-format on
}

void BrowserWindow::restoreMouseCursor() {
    // clang-format off
    MAIN_THREAD_ASYNC_EM_ASM(
        document.body.style.cursor = "";
        );
    // clang-format on
}

/* Does not apply to Browser */
void BrowserWindow::resize(const Size& size) {}

void BrowserWindow::show() {}

void BrowserWindow::hide() {}

void BrowserWindow::maximize() {}

void BrowserWindow::move(const Point& pos) {}

void BrowserWindow::showMouse() {}

void BrowserWindow::hideMouse() {}

int BrowserWindow::internalLoadMouseCursor(const ImagePtr& image, const Point& hotSpot) { return 0; }

void BrowserWindow::setTitle(const std::string_view title) {}

void BrowserWindow::setMinimumSize(const Size& minimumSize) {}

void BrowserWindow::setFullscreen(bool fullscreen) {}

void BrowserWindow::setIcon(const std::string& iconFile) {}


#endif // __EMSCRIPTEN__
