
--[[

     Awesome WM configuration template
     github.com/copycat-killer

--]]

-- {{{ Required libraries
local awesome, client, screen, tag = awesome, client, screen, tag
local pairs, string, os, table, tostring, tonumber, type = pairs, string, os, table, tostring, tonumber, type

local gears         = require("gears")
local awful         = require("awful")
                      require("awful.autofocus")
local wibox         = require("wibox")
local beautiful     = require("beautiful")
local naughty       = require("naughty")
local lain          = require("lain")
--local menubar       = require("menubar")
local freedesktop   = require("freedesktop")
local hotkeys_popup = require("awful.hotkeys_popup").widget
-- }}}

local liveruler = require("liveruler")

liveruler.init(naughty, awful)

beautiful.notification_icon_size = 128

naughty.config.defaults['icon_size'] = 64
naughty.config.defaults['width'] = 512
naughty.config.defaults['max_width'] = 512
naughty.config.defaults['height'] = 200
naughty.config.defaults['font'] = "xos4 Terminus 22"
naughty.config.defaults['icon'] = "/usr/share/icons/breeze-dark/actions/24/notifications.svg"

-- {{{ Error handling
if awesome.startup_errors then
    naughty.notify({ preset = naughty.config.presets.critical,
                     title = "Oops, there were errors during startup!",
                     text = awesome.startup_errors })
end

do
    local in_error = false
    awesome.connect_signal("debug::error", function (err)
        if in_error then return end
        in_error = true

        naughty.notify({ preset = naughty.config.presets.critical,
                         title = "Oops, an error happened!",
                         text = tostring(err) })
        in_error = false
    end)
end
-- }}}

-- {{{ Autostart windowless processes
local function run_once(cmd)
  local findme = cmd
  local firstspace = cmd:find(" ")
  if firstspace then
     findme = cmd:sub(0, firstspace-1)
  end
  awful.spawn.with_shell(string.format("pgrep -u $USER -x %s > /dev/null || (%s)", findme, cmd))
end

run_once("urxvtd")

-- }}}

-- {{{ Variable definitions
local chosen_theme = "ggp"
local modkey       = "Mod4"
local altkey       = "Mod1"
local terminal     = "urxvtc" or "xterm"
local editor       = os.getenv("EDITOR") or "nano" or "vi"
local gui_editor   = "subl3"
local browser      = "google-chrome-stable"

awful.util.terminal = terminal
awful.util.tagnames = { "1", "2", "3", "4", "5", "6", "7", "8", "9" }
awful.layout.layouts = {
    --awful.layout.suit.floating,
    awful.layout.suit.tile,
    awful.layout.suit.tile.left,
    awful.layout.suit.tile.bottom,
    awful.layout.suit.tile.top,
    --awful.layout.suit.fair,
    --awful.layout.suit.fair.horizontal,
    --awful.layout.suit.spiral,
    --awful.layout.suit.spiral.dwindle,
    awful.layout.suit.max,
    awful.layout.suit.max.fullscreen,
    --awful.layout.suit.magnifier,
    --awful.layout.suit.corner.nw,
    --awful.layout.suit.corner.ne,
    --awful.layout.suit.corner.sw,
    --awful.layout.suit.corner.se,
    --lain.layout.cascade,
    --lain.layout.cascade.tile,
    --lain.layout.centerwork,
    --lain.layout.centerwork.horizontal,
    --lain.layout.termfair,
    --lain.layout.termfair.center,
}
awful.util.taglist_buttons = awful.util.table.join(
                    awful.button({ }, 1, function(t) t:view_only() end),
                    awful.button({ modkey }, 1, function(t)
                                              if client.focus then
                                                  client.focus:move_to_tag(t)
                                              end
                                          end),
                    awful.button({ }, 3, awful.tag.viewtoggle),
                    awful.button({ modkey }, 3, function(t)
                                              if client.focus then
                                                  client.focus:toggle_tag(t)
                                              end
                                          end),
                    awful.button({ }, 4, function(t) awful.tag.viewnext(t.screen) end),
                    awful.button({ }, 5, function(t) awful.tag.viewprev(t.screen) end)
                )
awful.util.tasklist_buttons = awful.util.table.join(
                     awful.button({ }, 1, function (c)
                                              if c == client.focus then
                                                  c.minimized = true
                                              else
                                                  -- Without this, the following
                                                  -- :isvisible() makes no sense
                                                  c.minimized = false
                                                  if not c:isvisible() and c.first_tag then
                                                      c.first_tag:view_only()
                                                  end
                                                  -- This will also un-minimize
                                                  -- the client, if needed
                                                  client.focus = c
                                                  c:raise()
                                              end
                                          end),
                     awful.button({ }, 3, (function()
                         local instance = nil

                         return function ()
                             if instance and instance.wibox.visible then
                                 instance:hide()
                                 instance = nil
                             else
                                 instance = awful.menu.clients({ theme = { width = 250 } })
                             end
                        end
                     end)()),
                     awful.button({ }, 4, function ()
                                              awful.client.focus.byidx(1)
                                          end),
                     awful.button({ }, 5, function ()
                                              awful.client.focus.byidx(-1)
                                          end))

lain.layout.termfair.nmaster           = 3
lain.layout.termfair.ncol              = 1
lain.layout.termfair.center.nmaster    = 3
lain.layout.termfair.center.ncol       = 1
lain.layout.cascade.tile.offset_x      = 2
lain.layout.cascade.tile.offset_y      = 32
lain.layout.cascade.tile.extra_padding = 5
lain.layout.cascade.tile.nmaster       = 5
lain.layout.cascade.tile.ncol          = 2

local theme_path = string.format("%s/.config/awesome/themes/%s/theme.lua", os.getenv("HOME"), chosen_theme)
beautiful.init(theme_path)
-- }}}

-- {{{ Menu
-- App icons (full colour)
local function app_icon(name)
    for _, p in ipairs({
        "/usr/share/icons/hicolor/32x32/apps/" .. name .. ".png",
        "/usr/share/icons/hicolor/scalable/apps/" .. name .. ".svg",
        "/usr/share/icons/hicolor/16x16/apps/" .. name .. ".png",
        "/usr/share/pixmaps/" .. name .. ".png",
    }) do
        if gears.filesystem.file_readable(p) then return p end
    end
end

-- Adwaita symbolic icons are dark grey; recolour them to match the theme
local function sym_icon(path)
    path = "/usr/share/icons/Adwaita/symbolic/" .. path .. "-symbolic.svg"
    if not gears.filesystem.file_readable(path) then return nil end
    local surf = gears.surface.load_uncached_silently(path)
    return surf and gears.color.recolor_image(surf, beautiful.fg_normal) or nil
end

local function in_term(cmd) return terminal .. " -e " .. cmd end

local myawesomemenu = {
    { "hotkeys",     function() return false, hotkeys_popup.show_help end, sym_icon("devices/input-keyboard") },
    { "manual",      in_term("man awesome"),                                sym_icon("actions/help-about") },
    { "edit config", string.format("%s -e %s %s", terminal, editor, awesome.conffile), sym_icon("legacy/utilities-terminal") },
    { "restart",     awesome.restart,                                       sym_icon("actions/view-refresh") },
    { "quit",        function() awesome.quit() end,                         sym_icon("actions/application-exit") },
}

local webmenu = {
    { "firefox",       "firefox",              app_icon("firefox") },
    { "google chrome", "google-chrome-stable", app_icon("google-chrome") },
    { "qbittorrent",   "qbittorrent",          app_icon("qbittorrent") },
}

local filesmenu = {
    { "home",      "thunar",                                  sym_icon("places/user-home") },
    { "downloads", "thunar " .. os.getenv("HOME") .. "/Downloads", sym_icon("places/folder-download") },
    { "documents", "thunar " .. os.getenv("HOME") .. "/Documents", sym_icon("places/folder-documents") },
    { "pictures",  "thunar " .. os.getenv("HOME") .. "/Pictures",  sym_icon("places/folder-pictures") },
}

local mediamenu = {
    { "vlc",  "vlc",  app_icon("vlc") },
}

local devmenu = {
    { "neovim",  in_term("nvim"),  app_icon("nvim") },
    { "gengine", "dev-gengine.sh", sym_icon("categories/applications-utilities") },
}

local systemmenu = {
    { "volume",   "pavucontrol",          app_icon("org.pulseaudio.pavucontrol") },
    { "displays", "arandr",               sym_icon("devices/video-display") },
    { "network",  "nm-connection-editor", sym_icon("devices/network-wireless") },
    { "htop",     in_term("htop"),        app_icon("htop") },
}

local powermenu = {
    { "suspend",  "systemctl suspend",  sym_icon("status/weather-clear-night") },
    { "log out",  function() awesome.quit() end, sym_icon("actions/system-log-out") },
    { "reboot",   "systemctl reboot",   sym_icon("actions/system-reboot") },
    { "shutdown", "systemctl poweroff", sym_icon("actions/system-shutdown") },
}

awful.util.mymainmenu = awful.menu({
    theme = { width = 170, height = 20 },
    items = {
        { "terminal", terminal,    sym_icon("legacy/utilities-terminal") },
        { "firefox",  "firefox",   app_icon("firefox") },
        { "chrome",   "google-chrome-stable", app_icon("google-chrome") },
        { "thunar",   "thunar",    app_icon("org.xfce.thunar") },
        { "web",      webmenu,     sym_icon("devices/network-wireless") },
        { "files",    filesmenu,   sym_icon("places/folder") },
        { "media",    mediamenu,   sym_icon("categories/applications-multimedia") },
        { "dev",      devmenu,     sym_icon("categories/applications-utilities") },
        { "system",   systemmenu,  sym_icon("categories/applications-system") },
        { "awesome",  myawesomemenu, beautiful.awesome_icon },
        { "power",    powermenu,   sym_icon("actions/system-shutdown") },
    }
})
--menubar.utils.terminal = terminal -- Set the Menubar terminal for applications that require it
-- }}}

-- {{{ Screen
-- Re-set wallpaper when a screen's geometry changes (e.g. different resolution)
screen.connect_signal("property::geometry", function(s)
    -- Wallpaper
    if beautiful.wallpaper then
        local wallpaper = beautiful.wallpaper
        -- If wallpaper is a function, call it with the screen
        if type(wallpaper) == "function" then
            wallpaper = wallpaper(s)
        end
        gears.wallpaper.maximized(wallpaper, s, true)
    end
end)
-- Create a wibox for each screen and add it
awful.util.mysystray = wibox.widget.systray()
awful.screen.connect_for_each_screen(function(s)
    beautiful.at_screen_connect(s)
end)
-- }}}


-- Notification Center
-- local popup = require("botifs.notif-center.notif_popup")
-- }}}

-- {{{ Mouse bindings
root.buttons(awful.util.table.join(
    awful.button({ }, 2, function ()
        local focusedScreen = awful.screen.focused()
        naughty.notify({ text = "Set systray on screen "..focusedScreen.index })
        awful.util.mysystray:set_screen (focusedScreen)
    end),
    awful.button({ }, 3, function () awful.util.mymainmenu:toggle() end),
    awful.button({ }, 4, awful.tag.viewnext),
    awful.button({ }, 5, awful.tag.viewprev)
))
-- }}}

local focus_under_mouse = function()
    local c = mouse.object_under_pointer()
    if c then
      client.focus = c
      c:raise()
    end
    return c
end

-- Win+r launcher: rofi run (any $PATH command, rofi keeps its own history),
-- Ctrl+Tab switches to apps. Theme in run/launcher.rasi
local run_launcher = "rofi -show run -modi run,drun -display-run 'run ❯' -display-drun 'app ❯' -matching-negate-char '\\0'"
                  .. " -show-icons -theme " .. gears.filesystem.get_configuration_dir() .. "run/launcher.rasi"

-- {{{ Key bindings
globalkeys = awful.util.table.join(
    -- Take a screenshot
    -- https://github.com/copycat-killer/dots/blob/master/bin/screenshot
    awful.key({ altkey }, "p", function() awful.spawn("screenshot") end),

    -- Hotkeys
    -- awful.key({ modkey,           }, "s",      
    -- hotkeys_popup.show_help,
              -- {description="show help", group="awesome"}),


    -- personal widget notification center (needs the popup require above)
    -- awful.key({ modkey }, "d", function() popup.visible=not popup.visible end,
    --     {description = "show notification center", group = "awesome"}),

    -- Tag browsing
    awful.key({ modkey,           }, "Left",   awful.tag.viewprev,
              {description = "view previous", group = "tag"}),
    awful.key({ modkey,           }, "Right",  awful.tag.viewnext,
              {description = "view next", group = "tag"}),
    awful.key({ modkey,           }, "Escape", awful.tag.history.restore,
              {description = "go back", group = "tag"}),

    -- Non-empty tag browsing
    awful.key({ altkey }, "Left", function () lain.util.tag_view_nonempty(-1) end,
              {description = "view  previous nonempty", group = "tag"}),
    awful.key({ altkey }, "Right", function () lain.util.tag_view_nonempty(1) end,
              {description = "view  next nonempty", group = "tag"}),

    -- By direction client focus
    awful.key({ modkey }, "k",
        function()
            awful.client.focus.global_bydirection("down")
            if client.focus then client.focus:raise() end
        end),
    awful.key({ modkey }, "i",
        function()
            awful.client.focus.global_bydirection("up")
            if client.focus then client.focus:raise() end
        end),
    awful.key({ modkey }, "j",
        function()
            awful.client.focus.global_bydirection("left")
            if client.focus then client.focus:raise() end
        end),
    awful.key({ modkey }, "l",
        function()
            awful.client.focus.global_bydirection("right")
            if client.focus then client.focus:raise() end
        end),
    awful.key({ modkey,           }, "w", function () 
      awful.util.mymainmenu:show()
    end,
              {description = "show main menu", group = "awesome"}),
 
 
  -- By direction screen focus
    awful.key({ altkey }, "k",
        function()
            awful.screen.focus_bydirection("down")
            if client.focus then client.focus:raise() end
        end),
    awful.key({ altkey }, "i",
        function()
            awful.screen.focus_bydirection("up")
            if client.focus then client.focus:raise() end
        end),
    awful.key({ altkey }, "j",
        function()
            awful.screen.focus_bydirection("left")
            if client.focus then client.focus:raise() end
        end),
    awful.key({ altkey }, "l",
        function()
            awful.screen.focus_bydirection("right")
            if client.focus then client.focus:raise() end
        end),
    -- Layout manipulation
    awful.key({ modkey, "Shift"   }, "j", function () awful.client.swap.byidx(  1)    end,
              {description = "swap with next client by index", group = "client"}),
    awful.key({ modkey, "Shift"   }, "k", function () awful.client.swap.byidx( -1)    end,
              {description = "swap with previous client by index", group = "client"}),
    awful.key({ modkey, "Control" }, "j", function () awful.screen.focus_relative( 1) end,
              {description = "focus the next screen", group = "screen"}),
    awful.key({ modkey, "Control" }, "k", function () awful.screen.focus_relative(-1) end,
              {description = "focus the previous screen", group = "screen"}),
    awful.key({ modkey,           }, "u", awful.client.urgent.jumpto,
              {description = "jump to urgent client", group = "client"}),
    awful.key({ modkey,           }, "Tab",
        function ()
            awful.client.focus.history.previous()
            if client.focus then
                client.focus:raise()
            end
        end,
        {description = "go back", group = "client"}),

    -- Show/Hide Wibox
    awful.key({ modkey }, "b", function ()
        for s in screen do
            s.mywibox.visible = not s.mywibox.visible
            if s.mybottomwibox then
                s.mybottomwibox.visible = not s.mybottomwibox.visible
            end
        end
    end),

    -- On the fly useless gaps change
    awful.key({ altkey, "Control" }, "+", function () lain.util.useless_gaps_resize(1) end),
    awful.key({ altkey, "Control" }, "-", function () lain.util.useless_gaps_resize(-1) end),

    -- Dynamic tagging
    awful.key({ modkey, "Shift" }, "n", function () lain.util.add_tag() end),
    awful.key({ modkey, "Shift" }, "r", function () lain.util.rename_tag() end),
    awful.key({ modkey, "Shift" }, "Left", function () lain.util.move_tag(1) end),   -- move to next tag
    awful.key({ modkey, "Shift" }, "Right", function () lain.util.move_tag(-1) end), -- move to previous tag
    awful.key({ modkey, "Shift" }, "d", function () lain.util.delete_tag() end),

    -- Standard program
    awful.key({ modkey,           }, "Return", function () awful.spawn(terminal) end,
              {description = "open a terminal", group = "launcher"}),
    awful.key({ modkey, "Control" }, "r", awesome.restart,
              {description = "reload awesome", group = "awesome"}),
    awful.key({ modkey, "Shift"   }, "q", awesome.quit,
              {description = "quit awesome", group = "awesome"}),

    awful.key({ altkey, "Shift"   }, "l",     function () awful.tag.incmwfact( 0.05)          end,
              {description = "increase master width factor", group = "layout"}),
    awful.key({ altkey, "Shift"   }, "h",     function () awful.tag.incmwfact(-0.05)          end,
              {description = "decrease master width factor", group = "layout"}),
    awful.key({ modkey, "Shift"   }, "h",     function () awful.tag.incnmaster( 1, nil, true) end,
              {description = "increase the number of master clients", group = "layout"}),
    awful.key({ modkey, "Shift"   }, "l",     function () awful.tag.incnmaster(-1, nil, true) end,
              {description = "decrease the number of master clients", group = "layout"}),
    awful.key({ modkey, "Control" }, "h",     function () awful.tag.incncol( 1, nil, true)    end,
              {description = "increase the number of columns", group = "layout"}),
    awful.key({ modkey, "Control" }, "l",     function () awful.tag.incncol(-1, nil, true)    end,
              {description = "decrease the number of columns", group = "layout"}),
    awful.key({ modkey,           }, "space", function () awful.layout.inc( 1)                end,
              {description = "select next", group = "layout"}),
    awful.key({ modkey, "Shift"   }, "space", function () awful.layout.inc(-1)                end,
              {description = "select previous", group = "layout"}),

    awful.key({ modkey, "Control" }, "n",
              function ()
                  local c = awful.client.restore()
                  -- Focus restored client
                  if c then
                      client.focus = c
                      c:raise()
                  end
              end,
              {description = "restore minimized", group = "client"}),

    -- Dropdown application
    -- awful.key({ "Control" }, "`", function () awful.screen.focused().quake:toggle() end),

    -- Widgets popups
    -- awful.key({ altkey, }, "c", function () lain.widgets.calendar.show(7) end),
    -- awful.key({ altkey, }, "h", function () if beautiful.fs then beautiful.fs.show(7) end end),
    -- awful.key({ altkey, }, "w", function () if beautiful.weather then beautiful.weather.show(7) end end),


    -- Copy primary to clipboard (terminals to gtk)
    awful.key({ modkey }, "c", function () awful.spawn.with_shell("xsel | xsel -i -b") end),
    -- Copy clipboard to primary (gtk to terminals)
    awful.key({ modkey }, "v", function () awful.spawn.with_shell("xsel -b | xsel") end),

    -- User programs
    awful.key({ modkey }, "e", function () awful.spawn(gui_editor) end),
    awful.key({ modkey }, "q", function () awful.spawn(browser) end),

    -- Default
    --[[ Menubar
    awful.key({ modkey }, "p", function() menubar.show() end,
              {description = "show the menubar", group = "launcher"})
    --]]
    --[[ dmenu
    awful.key({ modkey }, "x", function ()
        awful.spawn(string.format("dmenu_run -i -fn 'Monospace' -nb '%s' -nf '%s' -sb '%s' -sf '%s'",
        beautiful.bg_normal, beautiful.fg_normal, beautiful.bg_focus, beautiful.fg_focus))
		end)
    --]]
    -- Prompt
    awful.key({ modkey }, "r", function () awful.spawn.with_shell(run_launcher) end,
              {description = "run launcher (rofi)", group = "launcher"}),

    awful.key({ modkey }, "x",
              function ()
                  awful.prompt.run {
                    prompt       = "Run Lua code: ",
                    textbox      = awful.screen.focused().mypromptbox.widget,
                    exe_callback = awful.util.eval,
                    history_path = awful.util.get_cache_dir() .. "/history_eval"
                  }
              end,
              {description = "lua execute prompt", group = "awesome"})
    --]]
)

clientkeys = awful.util.table.join(
    awful.key({ altkey, "Shift"   }, "m",      lain.util.magnify_client                         ),
    awful.key({ modkey,           }, "f",
        function (c)
            c.fullscreen = not c.fullscreen
            c:raise()
        end,
        {description = "toggle fullscreen", group = "client"}),
    awful.key({ modkey, "Shift"   }, "c",      function (c) c:kill()  end,
              {description = "close", group = "client"}),
    awful.key({ modkey }, "s",  liveruler.save                     ,
              {description = "liverule save", group = "client"}),
    awful.key({ modkey, "Control" }, "space",  awful.client.floating.toggle                     ,
              {description = "toggle floating", group = "client"}),
    awful.key({ modkey, "Control" }, "Return", function (c) c:swap(awful.client.getmaster()) end,
              {description = "move to master", group = "client"}),
    awful.key({ modkey,           }, "o",      function (c) c:move_to_screen()               end,
              {description = "move to screen", group = "client"}),
    awful.key({ modkey,           }, "t",      function (c) c.ontop = not c.ontop            end,
              {description = "toggle keep on top", group = "client"}),
    awful.key({ modkey,           }, "n",
        function (c)
            -- The client currently has the input focus, so it cannot be
            -- minimized, since minimized clients can't have the focus.
            c.minimized = true
        end ,
        {description = "minimize", group = "client"}),
    awful.key({ modkey,           }, "m",
        function (c)
            c.maximized = not c.maximized
            c:raise()
        end ,
        {description = "maximize", group = "client"})
)

-- Bind all key numbers to tags.
-- Be careful: we use keycodes to make it works on any keyboard layout.
-- This should map on the top row of your keyboard, usually 1 to 9.
for i = 1, 9 do
    globalkeys = awful.util.table.join(globalkeys,
        -- View tag only.
        awful.key({ modkey }, "#" .. i + 9,
                  function ()
                        local screen = awful.screen.focused()
                        local tag = screen.tags[i]
                        if tag then
                           tag:view_only()
                        end
                  end,
                  {description = "view tag #"..i, group = "tag"}),
        -- Toggle tag display.
        awful.key({ modkey, "Control" }, "#" .. i + 9,
                  function ()
                      local screen = awful.screen.focused()
                      local tag = screen.tags[i]
                      if tag then
                         awful.tag.viewtoggle(tag)
                      end
                  end,
                  {description = "toggle tag #" .. i, group = "tag"}),
        -- Move client to tag.
        awful.key({ modkey, "Shift" }, "#" .. i + 9,
                  function ()
                      if client.focus then
                          local tag = client.focus.screen.tags[i]
                          if tag then
                              client.focus:move_to_tag(tag)
                          end
                     end
                  end,
                  {description = "move focused client to tag #"..i, group = "tag"}),
        -- Toggle tag on focused client.
        awful.key({ modkey, "Control", "Shift" }, "#" .. i + 9,
                  function ()
                      if client.focus then
                          local tag = client.focus.screen.tags[i]
                          if tag then
                              client.focus:toggle_tag(tag)
                          end
                      end
                  end,
                  {description = "toggle focused client on tag #" .. i, group = "tag"})
    )
end

clientbuttons = awful.util.table.join(
    awful.button({ }, 1, function (c) client.focus = c; c:raise() end),
    awful.button({ modkey }, 1, awful.mouse.client.move),
    awful.button({ modkey }, 3, awful.mouse.client.resize))

-- Set keys
root.keys(globalkeys)
-- }}}

-- {{{ Rules
-- Rules to apply to new clients (through the "manage" signal).
awful.rules.rules = {
    -- All clients will match this rule.
    { rule = { },
      properties = { border_width = beautiful.border_width,
                     border_color = beautiful.border_normal,
                     focus = awful.client.focus.filter,
                     raise = true,
                     keys = clientkeys,
                     buttons = clientbuttons,
                     screen = awful.screen.preferred,
                     placement = awful.placement.no_overlap+awful.placement.no_offscreen,
                     size_hints_honor = false
     }
    },

    -- Titlebars
    { rule_any = { type = { "dialog", "normal" } },
      properties = { titlebars_enabled = true, focus = false } },

    -- Set Firefox to always map on the first tag on screen 1.
    --{ rule = { class = "Firefox" },
    --  properties = { screen = 1, tag = screen[1].tags[1] } },

    { rule = { class = "Gimp", role = "gimp-image-window" },
          properties = { maximized = true } },
    -- { rule = { class = "QtCreator" },
          -- properties = { maximized = true } },
    { rule = { class = "URxvt" },
          properties = { focus = true } },
    { rule = { class = "Guake" },
          properties = { focus = true, floating = true } },
}

-- Screens are found by their position, so placement doesn't depend on screen
-- indices or output names (which differ between machines)
local function screen_by_output(name)
  for s in screen do
    if s.outputs[name] then return s end
  end
end

-- With more than 3 monitors, HDMI-0 is the small one and is kept out of
-- the left-to-right ordering
local small = screen:count() > 3 and screen_by_output("HDMI-0") or nil

local ordered = {}
for s in screen do
  if s ~= small then table.insert(ordered, s) end
end
table.sort(ordered, function(a, b) return a.geometry.x < b.geometry.x end)

local left, middle, right = ordered[1], ordered[2], ordered[3]

local function place(rule, s, t)
  if s then
    table.insert(awful.rules.rules, { rule = rule, properties = { screen = s, tag = s.tags[t]} })
  end
end

-- Windows named "s<screen>t<tag>": s1 = right, s2 = middle, s3 = left, s4 = small
local numbered_screens = { right or screen[1], middle, left, small }
for i, s in pairs(numbered_screens) do
  for t =1,9 do
    place({ name = "s" .. i .. "t" .. t }, s, t)
  end
end


if screen:count() == 1 then
  table.insert(awful.rules.rules, { rule = { class = "Google-chrome" }, properties = { screen = 1, tag = screen[1].tags[2]} })
  table.insert(awful.rules.rules, { rule = { class = "Google-chrome", role = "pop-up" }, properties = { screen = 1, tag = screen[1].tags[2]} })
  table.insert(awful.rules.rules, { rule = { name = "livereload" }, properties = { screen = 1, tag = screen[1].tags[9]} })
  table.insert(awful.rules.rules, { rule = { name = "termDev" }, properties = { screen = 1, tag = screen[1].tags[6]} })
  table.insert(awful.rules.rules, { rule = { name = "vimDev" }, properties = { screen = 1, tag = screen[1].tags[4]} })

end

if screen:count() > 1 then
  place({ class = "Chromium" }, right, 1)
  place({ class = "Chromium", role = "pop-up" }, middle, 4)
  place({ name = "livereload" }, middle, 9)
  place({ name = "termDev" }, middle, 2)
  place({ name = "vimDev" }, right, 1)

  place({ name = "weechat" }, left, 1)
  -- Chrome windows fill these slots in order: left/2, middle/5, right/1.
  -- Extra windows go to middle/5. On awesome restart, Chrome windows keep
  -- the tag they were on.
  local chrome_slots = {}
  if left   then table.insert(chrome_slots, left.tags[2])   end
  if middle then table.insert(chrome_slots, middle.tags[5]) end
  if right  then table.insert(chrome_slots, right.tags[1])  end
  table.insert(awful.rules.rules, { rule = { class = "Google-chrome", type = "normal" }, callback = function(c)
    if awesome.startup or c.transient_for then return end
    local function has_chrome(t)
      for _, other in ipairs(t:clients()) do
        if other ~= c and other.class == "Google-chrome" then return true end
      end
    end
    local target = middle and middle.tags[5] or chrome_slots[1]
    for _, t in ipairs(chrome_slots) do
      if not has_chrome(t) then target = t break end
    end
    if target then c:move_to_tag(target) end
  end })
  place({ class = "[Ss]lack" }, left, 3)
  place({ class = "[Dd]iscord" }, left, 4)
  place({ class = "[Ss]team" }, left, 6)
  place({ class = "[Ss]kype" }, left, 4)
  place({ class = "Xephyr" }, right, 4)
  place({ class = "[Rr]emmina$" }, right, 9)
end

-- }}}

-- {{{ Signals
-- Signal function to execute when a new client appears.
client.connect_signal("manage", function (c)
    -- Set the windows at the slave,
    -- i.e. put it at the end of others instead of setting it master.
    -- if not awesome.startup then awful.client.setslave(c) end

    if awesome.startup and
      not c.size_hints.user_position
      and not c.size_hints.program_position then
        -- Prevent clients from being unreachable after screen count changes.
        awful.placement.no_offscreen(c)
    end

end)

-- On restart awesome puts clients back by global tag number (_NET_WM_DESKTOP), which shifts
-- whenever the screen order changes (e.g. a monitor plugged in after startup). Remember each
-- client's screen by output name and its tags instead.
awesome.register_xproperty("awesome_restore_tags", "string")

awesome.connect_signal("exit", function(restart)
  if not restart then return end
  for _, c in ipairs(client.get()) do
    local indices = {}
    for _, t in ipairs(c:tags()) do
      table.insert(indices, t.index)
    end
    c:set_xproperty("awesome_restore_tags", next(c.screen.outputs) .. ":" .. table.concat(indices, ","))
  end
end)

client.connect_signal("manage", function(c)
  if not awesome.startup then return end
  local output, indices = (c:get_xproperty("awesome_restore_tags") or ""):match("^(.-):(.*)$")
  local s = output and screen_by_output(output)
  if not s then return end
  local tags = {}
  for i in indices:gmatch("%d+") do
    table.insert(tags, s.tags[tonumber(i)])
  end
  if #tags > 0 then
    c.screen = s
    c:tags(tags)
  end
end)

-- Add a titlebar if titlebars_enabled is set to true in the rules.
client.connect_signal("request::titlebars", function(c)
    -- Custom
    if beautiful.titlebar_fun then
        beautiful.titlebar_fun(c)
        return
    end

    -- Default
    -- buttons for the titlebar
    local buttons = awful.util.table.join(
        awful.button({ }, 1, function()
            client.focus = c
            c:raise()
            awful.mouse.client.move(c)
        end),
        awful.button({ }, 3, function()
            client.focus = c
            c:raise()
            awful.mouse.client.resize(c)
        end)
    )

    awful.titlebar(c, {size = 16}) : setup {
        { -- Left
            awful.titlebar.widget.iconwidget(c),
            buttons = buttons,
            layout  = wibox.layout.fixed.horizontal
        },
        { -- Middle
            { -- Title
                align  = "center",
                widget = awful.titlebar.widget.titlewidget(c)
            },
            buttons = buttons,
            layout  = wibox.layout.flex.horizontal
        },
        { -- Right
            awful.titlebar.widget.floatingbutton (c),
            awful.titlebar.widget.maximizedbutton(c),
            awful.titlebar.widget.stickybutton   (c),
            awful.titlebar.widget.ontopbutton    (c),
            awful.titlebar.widget.closebutton    (c),
            layout = wibox.layout.fixed.horizontal()
        },
        layout = wibox.layout.align.horizontal
    }
end)

-- Enable sloppy focus, so that focus follows mouse.
client.connect_signal("mouse::enter", function(c)
    if awful.layout.get(c.screen) ~= awful.layout.suit.magnifier
        and awful.client.focus.filter(c) then
        client.focus = c
    end
end)

-- No border for maximized clients
client.connect_signal("focus",
    function(c)
        if c.maximized then -- no borders if only 1 client visible
            c.border_width = 0
        elseif #awful.screen.focused().clients > 1 then
            c.border_width = beautiful.border_width
            c.border_color = beautiful.border_focus
        end
    end)
client.connect_signal("unfocus", function(c) c.border_color = beautiful.border_normal end)
-- }}}

run_once("volumeicon")
run_once("qbat")
run_once("nm-applet")
