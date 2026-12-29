/*
 * Copyright (c) 2010-2026 OTClient <https://github.com/edubart/otclient>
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

#include "graphicalapplication.h"

#include <cmath>

#include "asyncdispatcher.h"
#include "clock.h"
#include "eventdispatcher.h"
#include "framework/graphics/declarations.h"
#include "garbagecollection.h"
#include "client/game.h"
#include "framework/graphics/drawpoolmanager.h"
#include "framework/graphics/graphics.h"
#include "framework/graphics/image.h"
#include "framework/graphics/particlemanager.h"
#include "framework/graphics/texturemanager.h"
#include "framework/input/mouse.h"
#include "framework/ui/uimanager.h"
#include <framework/util/stats.h>

#ifdef FRAMEWORK_SOUND
#include <framework/sound/soundmanager.h>
#endif

#ifdef __EMSCRIPTEN__
#include <emscripten/emscripten.h>
#endif
#include <framework/html/htmlmanager.h>
#include <framework/platform/platformwindow.h>

GraphicalApplication g_app;

void GraphicalApplication::init(std::vector<std::string>& args, ApplicationContext* context)
{
    Application::init(args, context);

    auto graphicalContext = static_cast<GraphicalApplicationContext*>(context);
    setDrawEvents(graphicalContext->getDrawEvents());

    // setup platform window
    g_window.init();
    g_window.hide();

    // set the window title color
    g_window.setTitleBarColor(Color::black);

    g_window.setOnResize([this](auto&& PH1) {
        if (!m_running) resize(PH1);
        else g_dispatcher.addEvent([&, PH1] { resize(PH1); });
    });

    g_window.setOnInputEvent([this](auto&& PH1) {
        if (!m_running) inputEvent(PH1);
        else g_dispatcher.addEvent([&, PH1] { inputEvent(PH1); });
    });

    g_window.setOnClose([this] { g_dispatcher.addEvent([this] { close(); }); });

    g_mouse.init();

    // initialize ui
    g_ui.init();

    // initialize graphics
    g_graphics.init();
    g_drawPool.init(graphicalContext->getSpriteSize());

    // fire first resize event
    resize(g_window.getSize());

#ifdef FRAMEWORK_SOUND
    // initialize sound
    g_sounds.init();
#endif

    m_mapProcessFrameCounter.init();
    m_graphicFrameCounter.init();
}

void GraphicalApplication::deinit()
{
    // hide the window because there is no render anymore
    g_window.hide();

    Application::deinit();
}

void GraphicalApplication::terminate()
{
    // destroy particles
    g_particles.terminate();

    // destroy any remaining widget
    g_html.terminate();
    g_ui.terminate();

    Application::terminate();
    m_terminated = false;

#ifdef FRAMEWORK_SOUND
    // terminate sound
    g_sounds.terminate();
#endif

    g_mouse.terminate();

    // terminate graphics
    g_drawPool.terminate();
    g_graphics.terminate();
    g_window.terminate();

    m_terminated = true;
}

#ifdef __EMSCRIPTEN__
void GraphicalApplication::mainLoop() {
    if (m_stopping) {
        emscripten_cancel_main_loop();
        MAIN_THREAD_EM_ASM({ window.location.reload(); });
        return;
    }
    mainPoll();

    if (!g_window.isVisible()) {
        stdext::millisleep(10);
        return;
    }

    // the browser lost the GL context: nothing to draw with until it is back
    // and the graphics are made again (ot-client#142)
    if (!g_graphics.canDraw())
        return;

    const auto FPS = [this] {
        m_mapProcessFrameCounter.setTargetFps(g_window.vsyncEnabled() || getMaxFps() || getTargetFps() ? 500u : 0u);
        return m_graphicFrameCounter.getFps();
    };

    {
        AutoStat s(STATS_RENDER, "DrawPool");
        g_drawPool.draw();
    }
    takePendingScreenshot();
    // (the browser shows the picture itself; the window tells the page of the first)
    g_window.swapBuffers();

    if (m_graphicFrameCounter.update()) {
        g_dispatcher.addEvent([this, fps = FPS()] {
            g_lua.callGlobalField("g_app", "onFps", fps);
        });
    }
}
#endif

bool GraphicalApplication::canDrawMap() const {
    using enum DrawPoolType;

    if (!m_drawEvents->canDraw(MAP))
        return false;

    // FOREGROUND is here only because of attached widgets on the map (like tile widgets)
    static constexpr std::array<DrawPoolType, 5> types{ MAP, LIGHT, FOREGROUND_MAP, CREATURE_INFORMATION, FOREGROUND };

    for (DrawPoolType type : types) {
        if (g_drawPool.isDrawing(type))
            return false;
    }
    return true;
}

void GraphicalApplication::run()
{
    // run the first poll
    mainPoll();
    poll();

    // show window
    g_window.show();

    // run the second poll
    mainPoll();
    poll();

    g_lua.callGlobalField("g_app", "onRun");

#ifndef __EMSCRIPTEN__
    const auto FPS = [this] {
        m_mapProcessFrameCounter.setTargetFps(g_window.vsyncEnabled() || getMaxFps() || getTargetFps() ? 500u : 0u);
        return m_graphicFrameCounter.getFps();
    };
#endif
    // THREAD - POOL & MAP
    const auto& mapThread = g_asyncDispatcher->submit_task([this] {
        BS::multi_future<void> tasks;

        g_luaThreadId = g_eventThreadId = stdext::getThreadId();
        while (!m_stopping) {
            poll();

            if (!g_window.isVisible()) {
                stdext::millisleep(10);
                continue;
            }

            if (g_game.isOnline()) {
                AutoStat s(STATS_RENDER, "DrawPreload");
                m_drawEvents->preLoad();
            }

            bool canDrawForeground = !g_drawPool.isDrawing(DrawPoolType::FOREGROUND) && m_drawEvents->canDraw(DrawPoolType::FOREGROUND);

            if (!g_game.isOnline() && canDrawForeground) {
                AutoStat s(STATS_RENDER, "DrawForegroundUI");
                g_ui.render(DrawPoolType::FOREGROUND);
            } else if (canDrawMap()) {
                if (canDrawForeground) {
                    tasks.emplace_back(g_asyncDispatcher->submit_task([] {
                        AutoStat s(STATS_RENDER, "DrawForegroundUI");
                        g_ui.render(DrawPoolType::FOREGROUND);
                    }));
                }

                static constexpr std::array<DrawPoolType, 2> types{ DrawPoolType::LIGHT, DrawPoolType::FOREGROUND_MAP };
                for (const auto type : types) {
                    if (m_drawEvents->canDraw(type)) {
                        tasks.emplace_back(g_asyncDispatcher->submit_task([this, type] {
                            AutoStat s(STATS_RENDER, type == DrawPoolType::LIGHT ? "DrawLight" : "DrawForegroundMap");
                            m_drawEvents->draw(type);
                        }));
                    }
                }

                {
                    AutoStat s(STATS_RENDER, "DrawMap");
                    m_drawEvents->draw(DrawPoolType::MAP);
                }

                tasks.wait();
                tasks.clear();
            }

            m_mapProcessFrameCounter.update();
        }
    });

#ifdef __EMSCRIPTEN__
    m_running = true;
    emscripten_set_main_loop(([] { g_app.mainLoop(); }), 0, 1);
#else
    m_running = true;
    while (!m_stopping) {
        mainPoll();

        if (!g_window.isVisible()) {
            stdext::millisleep(10);
            continue;
        }

        {
            AutoStat s(STATS_RENDER, "DrawPool");
            g_drawPool.draw();
        }
        takePendingScreenshot();

        // update screen pixels
        {
            AutoStat s(STATS_RENDER, "SwapBuffers");
            g_window.swapBuffers();
        }

        if (m_graphicFrameCounter.update()) {
            g_dispatcher.addEvent([this, fps = FPS()] {
                g_lua.callGlobalField("g_app", "onFps", fps);
            });
        }
    }
#endif
    mapThread.wait();

    m_running = false;
    m_stopping = false;

    g_luaThreadId = g_eventThreadId = -1;
}

void GraphicalApplication::poll()
{
    GarbageCollection::poll();

    Application::poll();

#ifdef FRAMEWORK_SOUND
    g_sounds.poll();
#endif

    g_particles.poll();

#ifdef __EMSCRIPTEN__
    g_ui.publishTextInputs();
#endif

    if (!g_window.isVisible()) {
        g_textDispatcher.poll();
    }
}
void GraphicalApplication::mainPoll()
{
    AutoStat s(STATS_MAIN, "MainPoll");
    {
        AutoStat s2(STATS_MAIN, "ClockUpdate");
        g_clock.update();
    }
    // (its events are GL work mostly: they wait while the GL context is lost)
    if (!g_graphics.isContextLost()) {
        AutoStat s2(STATS_MAIN, "DispatcherPoll");
        g_mainDispatcher.poll();
    }
    {
        AutoStat s2(STATS_MAIN, "WindowPoll");
        g_window.poll();
    }
    {
        AutoStat s2(STATS_MAIN, "TexturePoll");
        g_textures.poll();
    }
}

void GraphicalApplication::close()
{
    m_onInputEvent = true;
    Application::close();
    m_onInputEvent = false;
}

static constexpr bool USE_FRAMEBUFFER = false;
void GraphicalApplication::resize(const Size& size)
{
    const float scale = g_window.getDisplayDensity();
    g_graphics.resize(size);

    m_onInputEvent = true;
    g_ui.resize(size / scale);
    m_onInputEvent = false;

    // The UI is drawn at the screen's real pixel size where the screen has
    // more than one per CSS pixel (Sharpness High, ot-client#69): its
    // framebuffer gets the whole part of the pixel ratio as real pixels per
    // UI coordinate. Smooth images (icons, the round buttons) gain from it;
    // bitmap text and pixel art look the same.
    const float pixelScale = std::max(1.f, std::floor(g_window.getPixelRatio() + 0.01f));
    g_mainDispatcher.addEvent([size, scale, pixelScale] {
        auto* foreground = g_drawPool.get(DrawPoolType::FOREGROUND);
        foreground->setFramebufferPixelScale(pixelScale);
        foreground->setFramebuffer(size / scale);
        // what is left to stretch: by a whole number pixel-exact (crisp);
        // others need smoothing (ot-client#66)
        const float stretch = scale / pixelScale;
        foreground->setFramebufferSmooth(std::abs(stretch - std::round(stretch)) > 0.01f);
    });
}

void GraphicalApplication::inputEvent(const InputEvent& event)
{
    m_onInputEvent = true;
    g_ui.inputEvent(event);
    m_onInputEvent = false;
}

bool GraphicalApplication::isLoadingAsyncTexture() { return m_loadingAsyncTexture || (m_drawEvents && m_drawEvents->isLoadingAsyncTexture()); }
bool GraphicalApplication::isScaled() { return g_window.getDisplayDensity() != 1.f; }
void GraphicalApplication::setLoadingAsyncTexture(bool v) {
    if (m_drawEvents && m_drawEvents->isUsingProtobuf())
        v = true;
    else if (isEncrypted())
        v = false;

    m_loadingAsyncTexture = v;

    if (m_drawEvents)
        m_drawEvents->onLoadingAsyncTextureChanged(v);
}

void GraphicalApplication::doScreenshot(std::string file)
{
    if (file.empty()) {
        file = "screenshot.png";
    }

    // taken right after the next frame is drawn (takePendingScreenshot): in
    // the browser the canvas is cleared once a frame is shown, so reading it
    // at any other time gives a black picture (ot-client#67)
    g_mainDispatcher.addEvent([this, file] { m_screenshotFile = file; m_screenshotArea = {}; });
}

void GraphicalApplication::doScreenshotArea(std::string file, const int x, const int y, const int width, const int height)
{
    if (file.empty() || width <= 0 || height <= 0)
        return;
    g_mainDispatcher.addEvent([this, file, x, y, width, height] {
        m_screenshotFile = file;
        m_screenshotArea = Rect(x, y, width, height);
    });
}

void GraphicalApplication::takePendingScreenshot()
{
    if (m_screenshotFile.empty())
        return;
    const std::string file = m_screenshotFile;
    m_screenshotFile.clear();

    const Size screen = g_graphics.getViewportSize();
    // the whole screen, or the part asked for (kept inside the screen)
    Rect area = m_screenshotArea.isValid() ? m_screenshotArea.intersection(Rect(0, 0, screen)) : Rect(0, 0, screen);
    m_screenshotArea = {};
    if (!area.isValid())
        return;
    const Size resolution = area.size();
    const int width = resolution.width();
    const int height = resolution.height();
    auto pixels = std::make_shared<std::vector<uint8_t>>(width * height * 4 * sizeof(GLubyte), 0);
    // (GL rows count from the bottom)
    glReadPixels(area.x(), screen.height() - area.y() - height, width, height, GL_RGBA, GL_UNSIGNED_BYTE, pixels->data());

    g_asyncDispatcher->detach_task([resolution, pixels, file] {
        try {
            Image image(resolution, 4, pixels->data());
            image.flipVertically();
            image.setOpacity(255);
            image.savePNG(file);
        } catch (stdext::exception& e) {
            g_logger.error(std::string("Can't do screenshot: ") + e.what());
        }
    });
}

void GraphicalApplication::doMapScreenshot(std::string fileName)
{
    if (m_drawEvents) m_drawEvents->doMapScreenshot(fileName);
}

// Bitmap fonts are drawn without smoothing, so a font pixel covers as many
// screen (canvas) pixels as the scale gives, rounded: at 1.5, every other
// pixel is twice as wide as the one before it, and the letters look uneven
// and blocky. The page then shows the canvas at devicePixelRatio / pixel
// ratio device pixels per canvas pixel, also without smoothing
// (image-rendering: crisp-edges), which must come out whole as well. So: a
// whole number of canvas pixels that is a whole number of device pixels,
// the closest to the target (the smaller one on a tie); a plain whole number
// where the device's ratio allows none (an odd one, like 2.625).
float GraphicalApplication::getCrispTextScale(const float target) const
{
    const float devicePerCanvas = std::max(1.f, g_window.getDevicePixelRatio() / g_window.getPixelRatio());
    const int nearest = std::max(1, static_cast<int>(std::round(target)));
    int best = 0;
    for (int scale = 1; scale <= nearest * 2; ++scale) {
        const float device = scale * devicePerCanvas;
        if (std::abs(device - std::round(device)) > 0.01f)
            continue;
        if (best == 0 || std::abs(scale - target) < std::abs(best - target))
            best = scale;
    }
    return static_cast<float>(best > 0 ? best : nearest);
}

// The HUD scale is in CSS pixels; the density is that times the pixel ratio
float GraphicalApplication::getHUDScale() const { return g_window.getDisplayDensity() / g_window.getPixelRatio(); }
void GraphicalApplication::setHUDScale(const float v) {
    g_window.setDisplayDensity(v * g_window.getPixelRatio());
    resize(g_graphics.getViewportSize());
}
