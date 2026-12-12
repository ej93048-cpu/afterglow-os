"""What Afterglow Settings shows in its sidebar, and where each way in leads.

Pure data and string handling (no Qt, nothing run), so the tests can load it alone.

Each sidebar entry is one of:
  page  one of our own pages, drawn in the window
  app   another Afterglow app (Updates, Storage, Backup, Controllers)
  kcm   a KDE settings module: shown in its own small window by kcmshell6. These cover
        everything KDE's System Settings had that we don't draw ourselves, so removing
        System Settings takes nothing away.
"""

# Our own pages, and the KDE module each one replaces. Anything that asks for one of
# these modules (KDE's "Configure Display Settings…", the Network applet's "Configure…",
# `systemsettings kcm_pulseaudio`...) lands on our page instead.
OWN_PAGES = {
    "home": [],
    "display": ["kcm_kscreen"],
    "sound": ["kcm_pulseaudio"],
    "network": ["kcm_networkmanagement"],
    "bluetooth": ["kcm_bluetooth"],
    "appearance": ["kcm_lookandfeel", "kcm_colors", "kcm_wallpaper", "kcm_landingpage"],
    "notifications": ["kcm_notifications"],
    "power": ["kcm_powerdevilprofilesconfig", "powerdevilprofilesconfig"],
    "games": [],
    "about": ["kcm_about-distro", "about-distro"],
}
KCM_TO_PAGE = {kid: page for page, kids in OWN_PAGES.items() for kid in kids}

# The sidebar, top to bottom. "more" entries are KDE modules shown only when installed.
SECTIONS = [
    {"title": "", "items": [
        {"key": "home", "name": "Home", "icon": "go-home-symbolic", "page": "home",
         "description": "Search and the settings you use most",
         "keywords": "start overview quick"},
    ]},
    {"title": "System", "items": [
        {"key": "display", "name": "Display", "icon": "monitor-symbolic", "page": "display",
         "description": "Refresh rate, resolution, size and arrangement",
         "keywords": "screen monitor resolution refresh rate hz scale size rotation hdr vrr freesync brightness tearing"},
        {"key": "sound", "name": "Sound", "icon": "audio-volume-high-symbolic", "page": "sound",
         "description": "Speakers, headsets and microphones",
         "keywords": "audio volume speaker speakers headphones headset microphone mic output input hdmi"},
        {"key": "notifications", "name": "Notifications", "icon": "notifications-symbolic", "page": "notifications",
         "description": "Do Not Disturb and app notifications",
         "keywords": "do not disturb dnd alerts popups quiet focus"},
        {"key": "power", "name": "Power", "icon": "battery-full-charging-symbolic", "page": "power",
         "description": "Performance mode, sleep and battery",
         "keywords": "energy battery sleep suspend screen off performance power saver balanced profile"},
        {"key": "storage", "name": "Storage", "icon": "drive-harddisk-symbolic", "app": "org.afterglow.Storage",
         "description": "See what's using space and free it up",
         "keywords": "disk space clean cleaner free shader cache proton prefix runtime"},
    ]},
    {"title": "Connections", "items": [
        {"key": "network", "name": "Network", "icon": "network-wireless-symbolic", "page": "network",
         "description": "Wi-Fi, Ethernet and VPN",
         "keywords": "wifi wi-fi wireless ethernet internet vpn connection hotspot"},
        {"key": "bluetooth", "name": "Bluetooth", "icon": "network-bluetooth-symbolic", "page": "bluetooth",
         "description": "Headphones, controllers and other devices",
         "keywords": "pair devices headset headphones mouse keyboard"},
    ]},
    {"title": "Personalise", "items": [
        {"key": "appearance", "name": "Appearance", "icon": "draw-brush",
         "page": "appearance", "description": "Wallpaper, accent colour, animations and Night Light",
         "keywords": "theme colour color accent wallpaper background living animation speed night light warm click"},
    ]},
    {"title": "Gaming", "items": [
        {"key": "games", "name": "Games", "icon": "applications-games-symbolic", "page": "games",
         "description": "Launchers, Game Mode and the performance overlay",
         "keywords": "steam heroic proton protondb compatibility rating protonup mangohud overlay fps gamemode boost priority"},
        {"key": "controllers", "name": "Controllers", "icon": "input-gamepad-symbolic", "app": "org.afterglow.Controllers",
         "description": "Pair controllers and check their batteries",
         "keywords": "gamepad joystick dualsense xbox 8bitdo switch pad battery"},
    ]},
    {"title": "Account and system", "items": [
        {"key": "accounts", "name": "Your account", "icon": "system-users-symbolic", "kcm": "kcm_users",
         "description": "Your name, password and picture",
         "keywords": "user users password login avatar picture photo"},
        {"key": "updates", "name": "Updates", "icon": "system-software-update-symbolic", "app": "org.afterglow.Updates",
         "description": "Keep Afterglow OS and your apps up to date",
         "keywords": "upgrade software system flatpak rollback"},
        {"key": "backup", "name": "Backup", "icon": "document-save-symbolic", "app": "org.afterglow.Backup",
         "description": "Back up files, game saves and settings, and restore them",
         "keywords": "backup restore saves copy drive usb nas server"},
        {"key": "about", "name": "About this PC", "icon": "help-about-symbolic", "page": "about",
         "description": "Afterglow OS version, processor, graphics and memory",
         "keywords": "system information info version cpu gpu ram memory kernel hostname name specs"},
    ]},
]

# Every other KDE module, grouped. Shown under "More settings" (each opens in its own
# window); a module that isn't installed is left out. Modules installed but not listed
# here still turn up in search, so nothing KDE offers is out of reach.
MORE = [
    ("Mouse and keyboard", [
        ("kcm_mouse", "Mouse"), ("kcm_touchpad", "Touchpad"), ("kcm_keyboard", "Keyboard"),
        ("kcm_keys", "Shortcuts"), ("kcm_tablet", "Drawing tablet"),
        ("kcm_virtualkeyboard", "On-screen keyboard"), ("kcm_touchscreen", "Touchscreen"),
    ]),
    ("Devices", [
        ("kcm_printer_manager", "Printers"), ("kcm_device_automounter", "Removable drives"),
        ("kcm_solid_actions", "When a drive is plugged in"), ("kcm_kamera", "Cameras"),
        ("kcm_mobile_broadband", "Mobile broadband"), ("kcm_kdeconnect", "Phone (KDE Connect)"),
        ("kcm_thunderbolt", "Thunderbolt"),
    ]),
    ("Look and feel", [
        ("kcm_fonts", "Fonts"), ("kcm_icons", "Icons"), ("kcm_cursortheme", "Cursors"),
        ("kcm_style", "App style"), ("kcm_desktoptheme", "Plasma style"),
        ("kcm_kwindecoration", "Window title bars"), ("kcm_splashscreen", "Splash screen"),
        ("kcm_sddm", "Login screen"), ("kcm_kwin_effects", "Desktop effects"),
        ("kcm_lookandfeel", "Global theme"), ("kcm_colors", "Colour schemes"),
    ]),
    ("Windows and desktop", [
        ("kcm_kwinoptions", "Window behaviour"), ("kcm_kwin_virtualdesktops", "Virtual desktops"),
        ("kcm_kwintabbox", "Task switcher"), ("kcm_kwinscreenedges", "Screen edges"),
        ("kcm_kwinrules", "Window rules"), ("kcm_kwinxwayland", "Legacy X11 apps"),
        ("kcm_workspace", "General behaviour"), ("kcm_activities", "Activities"),
        ("kcm_screenlocker", "Lock screen"), ("kcm_smserver", "Desktop session"),
    ]),
    ("Apps", [
        ("kcm_componentchooser", "Default apps"), ("kcm_filetypes", "File associations"),
        ("kcm_autostart", "Start with the PC"), ("kcm_plasmasearch", "Search"),
        ("kcm_baloofile", "File search"), ("kcm_recentFiles", "Recent files"),
        ("kcm_flatpak", "Flatpak permissions"), ("kcm_app-permissions", "App permissions"),
    ]),
    ("Region and accessibility", [
        ("kcm_regionandlang", "Language and region"), ("kcm_clock", "Date and time"),
        ("kcm_access", "Accessibility"), ("kcm_spellchecking", "Spell check"),
    ]),
    ("Accounts and privacy", [
        ("kcm_kaccounts", "Online accounts"), ("kcm_feedback", "User feedback"),
        ("kcm_push_notifications", "Push services"),
    ]),
    ("Advanced", [
        ("kcm_firewall", "Firewall"), ("kcm_kded", "Background services"),
        ("kcm_proxy", "Proxy"), ("kcm_netpref", "Connection timeouts"),
        ("kcm_smb", "Windows shares"), ("kcm_webshortcuts", "Web search keywords"),
        ("kcm_qtquicksettings", "Graphics rendering"), ("kcm_kwinsupportinfo", "KWin details"),
    ]),
]

# Words people type for things that live in a KDE module, so search finds them.
MORE_KEYWORDS = {
    "kcm_keys": "keyboard shortcuts hotkeys bindings",
    "kcm_componentchooser": "default browser email terminal file manager",
    "kcm_autostart": "startup login autostart",
    "kcm_regionandlang": "language locale region format units currency",
    "kcm_clock": "time zone timezone date clock ntp",
    "kcm_printer_manager": "printer printing scanner",
    "kcm_sddm": "login screen sddm",
    "kcm_kwindecoration": "title bar buttons borders",
}


def sidebar(installed=None):
    """SECTIONS plus a "More settings" section per MORE group, for installed modules only
    (installed: set of module ids, or None to list every one)."""
    out = [dict(s, items=[dict(i) for i in s["items"]]) for s in SECTIONS]
    for title, mods in MORE:
        items = [{"key": kid, "name": name, "kcm": kid, "icon": "", "more": True,
                  "description": "", "keywords": MORE_KEYWORDS.get(kid, "")}
                 for kid, name in mods if installed is None or kid in installed]
        if items:
            out.append({"title": title, "more": True, "items": items})
    return out


def own_items():
    return [i for s in SECTIONS for i in s["items"]]


def route(args):
    """Where a command line (ours, or one meant for KDE's `systemsettings`) leads.

    Returns ("page", key), ("kcm", module, extra_args) or ("home",).
      []                                   -> home
      ["display"] / ["games"]              -> our page
      ["kcm_kscreen"] / ["kscreen"]        -> our Display page
      ["kcm_mouse"]                        -> KDE's mouse module in its own window
      ["kcm_networkmanagement", "--args", "uuid"]  -> KDE's module (it was asked for
                                              something particular we don't draw)
    """
    words = [a for a in args if a]
    extra = []
    if "--args" in words:
        i = words.index("--args")
        extra = words[i + 1:i + 2]
        words = words[:i] + words[i + 2:]
    words = [w for w in words if not w.startswith("-")]
    if not words:
        return ("home",)
    name = words[0]
    if name.endswith(".desktop"):
        name = name[:-len(".desktop")]
    if name in OWN_PAGES:
        return ("page", name)
    kid = name if name.startswith("kcm_") else "kcm_" + name
    if not extra:
        page = KCM_TO_PAGE.get(name) or KCM_TO_PAGE.get(kid)
        if page:
            return ("page", page)
    if not _safe(kid):
        return ("home",)
    return ("kcm", kid, extra)


def _safe(kid):
    return all(c.isalnum() or c in "_-." for c in kid) and len(kid) < 80
