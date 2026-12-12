-- host.lua — Dell XPS (laptop)
-- Required at the end of hypr/.config/hypr/hyprland.lua.
-- Lua executes top to bottom, so anything here wins over the shared base.

-- HiDPI internal panel. Unknown-1 is a phantom output this machine advertises.
hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 2 })
hl.monitor({ output = "Unknown-1", disabled = true })
-- Pinned, not auto: auto pushes the panel to the right of the headless output below, edge to
-- edge, and the cursor can then wander onto a screen nobody can see.
hl.monitor({ output = "eDP-1", mode = "preferred", position = "0x0", scale = 2 })

-- A screen nobody looks at, for Claude's Chrome on workspace 10. A window on a hidden workspace
-- stops drawing, so its screenshots hang; here it keeps drawing, well clear of the panel's edge.
hl.monitor({ output = "claude", mode = "1600x1000", position = "8000x0", scale = 1 })
hl.workspace_rule({ workspace = "10", monitor = "claude", default = true, persistent = true })
hl.on("hyprland.start", function()
    hl.exec_cmd("hyprctl output create headless claude")
end)

-- GPU vendor env for hardware video accel. This is an Optimus laptop — the
-- Intel iGPU drives the display by default (NVIDIA is on-demand via the PRIME
-- toggle below), so VA-API/GLX need to target Intel, not NVIDIA. Forcing
-- nvidia here (as the shared base config used to) breaks hardware video
-- decode for anything using VA-API, including Moonlight.
hl.env("LIBVA_DRIVER_NAME", "iHD")
hl.env("__GLX_VENDOR_LIBRARY_NAME", "mesa")

-- Backlight — requires a /sys/class/backlight device
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("brightnessctl set 5%+"), { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl set 5%-"), { locked = true, repeating = true })

-- Lid
hl.bind("switch:Lid Switch", hl.dsp.exec_cmd("~/.local/bin/lock-if-enabled"), { locked = true })
-- Panel off while the lid is shut. Without this, a lid closed under caffeine (which inhibits the
-- suspend and stops hypridle) leaves the backlight on and the shell rendering into a panel pressed
-- against the keyboard deck. Only eDP-1 goes dark, so an external monitor keeps working.
hl.bind("switch:on:Lid Switch",  hl.dsp.dpms({ action = "off", monitor = "eDP-1" }), { locked = true })
hl.bind("switch:off:Lid Switch", hl.dsp.dpms({ action = "on",  monitor = "eDP-1" }), { locked = true })

-- Audio — EasyEffects DSP to compensate for the tiny built-in speakers.
-- First line runs the background processor; second re-applies the preset each
-- login (also primes it as "last used"). Tweak or swap the preset in the GUI.
hl.on("hyprland.start", function()
    hl.exec_cmd("easyeffects --service-mode --hide-window")
    hl.exec_cmd("sleep 3 && easyeffects -l XPS15-Speakers")
end)

-- Battery
hl.bind("SUPER + F2",         hl.dsp.exec_cmd("~/.local/bin/batterypopup"))
hl.bind("SUPER + SHIFT + F2", hl.dsp.exec_cmd("~/.local/bin/batterypopup --persist"))

-- Touchpad
hl.bind("SUPER + F10",         hl.dsp.exec_cmd("~/.local/bin/touchpad-status"))
hl.bind("SUPER + SHIFT + F10", hl.dsp.exec_cmd("~/.local/bin/touchpad-toggle"))

-- PRIME dGPU toggle — hybrid graphics only. Never define this on a machine
-- where the NVIDIA card is the only GPU driving the display.
hl.bind("SUPER + F11",         hl.dsp.exec_cmd("~/.local/bin/gpu-status"))
hl.bind("SUPER + SHIFT + F11", hl.dsp.exec_cmd("~/.local/bin/gpu-toggle"))

hl.config({
    -- The panel is SDR (8-bit, srgb). With auto-HDR on, fullscreen video that tags itself HDR
    -- (Chrome on Hulu) flips the output to HDR and comes out washed out.
    render = {
        cm_auto_hdr = 0,
    },

    input = {
        touchpad = {
            natural_scroll       = true,
            tap_to_click         = true,
            clickfinger_behavior = true,
        },
    },
})

hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
