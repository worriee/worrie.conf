// One detailed paragraph per card, keyed by the card path.
export const DETAILS = {
  'worriee/uveworkflow':
    'A portable AI coding workflow template (v9.0) that installs eight persona modes and a seven-layer memory system into a project. One-letter flags route work to the matching persona, memory files carry context across sessions, and the installer supports OpenCode, Claude Code, Kilo, Pi, Roo, Cline and Antigravity templates. It is MIT licensed and distributed as the Ultimate Vibe Experience.',
  'worriee/pi-worrie':
    'A personal agentic workflow for the Pi agent, built as a leaner take on uveworkflow. It ships Pi extensions for self-updating and persona skills, injects the embedded rules into every session so no workspace files are needed, and exposes the same single-letter flags. It is marked discontinued because the machine lacked RAM for local AI.',
  'sessions/.local/bin/dots.sh':
    'Runs once a day at 6 PM to back up your dotfiles. It copies the live configs from your home folder into the linux-dotfiles repo (including dconf keybinding dumps), then commits and pushes only when something actually changed. Every run prints a single summary line and appends it to dots.log.',
  'sessions/.local/bin/sessions.sh':
    'Runs at 6 PM alongside the dotfile backup. It exports your opencode sessions as Markdown (reasoning dropped, compaction summaries kept, split every 500k words) and saves raw CommandCode transcripts as JSONL, one file per session. It also prunes exports for sessions that no longer exist, mirrors your *.sh scripts, and pushes everything to the private sessions repo.',
  'sessions/.local/bin/organize.sh':
    'Cleans up your home folder by sorting loose files into Documents, Pictures, Obsidian, Videos, Music and Others based on their extension. Pass --dry-run to see what would move without touching anything. Every move is logged.',
  'dotfiles/common-setup.sh':
    "Restores this repo's dotfiles onto a fresh laptop, copying from the repo back into $HOME (the reverse of dots.sh). It reads its lane list from dots.sh at run time, so new sync lines are picked up automatically. Run with --check to list the lanes without changing anything; it never deletes files and keeps a .pre-restore copy of everything it replaces.",
  'dotfiles/common/.config/systemd/user/backup-daily.timer':
    'A systemd user timer that fires the backup chain every day at 18:00. Persistent=true means a missed run is caught up the next time the machine is on. It starts backup-daily.service.',
  'dotfiles/common/.config/systemd/user/backup-daily.service':
    'A oneshot service that runs the evening backup chain in order: organize.sh, then dots.sh, then sessions.sh. It is given a 15-minute timeout so a stuck step cannot hang forever.',
  'dotfiles/common/.config/systemd/user/freellmapi.service':
    "Keeps the FreeLLMAPI local router running. It starts the Node server from ~/freellmapi, loads that project's .env, waits for the network to come online, and restarts automatically if the process crashes.",
  'dotfiles/etc/systemd/system/ollama.service.d/override.conf':
    'A systemd drop-in for the Ollama service. It overrides one setting only: OLLAMA_NUM_THREADS=4, so Ollama uses four CPU threads.',
  'dotfiles/xfce/drivers/mt7902':
    'A driver bundle for the MediaTek MT7902 wireless chip, split into mt7902-wifi and mt7902-bt folders. It provides the firmware and driver files needed to bring up Wi-Fi and Bluetooth on laptops using that chip.',
  'dotfiles/common/.bashrc':
    'Bash startup file for interactive, non-login shells. It returns early when the shell is not interactive, then sets up the prompt, aliases and environment for normal terminal use.',
  'dotfiles/common/.config/fish/config.fish':
    'The fish shell equivalent of .bashrc. It removes the welcome banner, tunes autosuggestion colors for the dark kitty theme, and loads nvm through a bash shim so node, npm and npx resolve the default Node version.',
  'dotfiles/common/.config/starship.toml':
    'Configures the Starship prompt. It builds a powerline-style format with the last status, the current directory and the git branch, each segment colored and shaped with its own background.',
  'dotfiles/common/.config/kitty/kitty.conf':
    'Main kitty terminal configuration. It sets JetBrains Mono at size 10, 12px padding, 60% background opacity with a 32px blur, and hides window decorations while disabling remembered window sizes.',
  'dotfiles/common/.config/kitty/Gruvbox Dark Hard.conf':
    'A kitty color theme using the Gruvbox Dark Hard palette: #1d2021 background, #ebdbb2 foreground and #d65d0e selection. It themes the whole terminal, including cursor, tabs and borders.',
  'dotfiles/common/.config/niri/config.kdl':
    'Main niri configuration, written in KDL. niri is a scrollable tiling Wayland compositor, and this file tunes gestures, hot corners and the rest of the desktop behavior.',
  'dotfiles/common/.config/niri/dms/binds.kdl':
    'The DMS keybind set for niri. It maps shortcuts for screenshots, volume, the app launcher, lock screen, night mode, settings and the dash, mostly by calling dms ipc actions.',
  'dotfiles/common/.config/niri/dms/layout.kdl':
    'The layout half of the DMS niri config. It is auto-generated by DMS (marked do not edit) and sets gaps, border width and related window layout values.',
  'dotfiles/common/.config/dms/settings.json':
    'Settings for Dank Material Shell, the desktop shell used with niri. It stores window rules, mouse acceleration, plugin options and a config version so the shell knows how to read it.',
  'dotfiles/common/.config/dms/firefox.css':
    'A Firefox userChrome stylesheet that themes the browser chrome. It defines Material-style color variables, so the UI follows the same dark palette as the rest of the desktop.',
  'dotfiles/common/.config/dms/themes/gnomeAdwaita/theme.json':
    'Defines a GNOME Adwaita inspired theme for DMS. It lists the theme metadata plus dark-mode color roles such as primary, containers and text.',
  'dotfiles/xfce/.config/picom/picom.conf':
    'Configuration for picom, the X11 compositor. It uses the glx backend with vsync, and gives active and inactive windows slightly different opacity so the focused window stands out.',
  'dotfiles/xfce/.config/rofi/config.rasi':
    "Main rofi launcher configuration, adapted from adi1090x's setup. It controls how the launcher is laid out, positioned and styled when rofi opens.",
  'dotfiles/xfce/.config/rofi/colors/gruvbox.rasi':
    'The Gruvbox color palette for rofi. It defines the background, foreground and accent colors that the rofi theme references.',
  'dotfiles/common/.config/zed/settings.json':
    'User settings for the Zed editor. It starts from the VSCode keymap and then customizes editor behavior and appearance.',
  'dotfiles/common/.config/zed/keymap.json':
    'Custom keybindings for Zed. Each entry pairs a key combination with an action under a given editor context.',
  'dotfiles/common/.config/zed/themes/dank-zed-theme.json':
    'A Zed theme called DankShell Dark, built from a base16 palette. It defines the accent, background, text and syntax colors used across the editor.',
  'dotfiles/common/.config/mpv/mpv.conf':
    'Configuration for the mpv media player. It enables safe hardware decoding, the GPU/Wayland video output, saved playback positions and watch history, and fills the screen with panscan.',
  'dotfiles/common/.config/mpv/scripts/queue-episodes.lua':
    'An mpv Lua script that queues the next episodes automatically. When a single file is playing, it looks at the file name, finds the following episodes and appends them to the playlist.',
  'dotfiles/common/.config/fastfetch/config.jsonc':
    'The fastfetch system-info layout. It draws a kitty-rendered logo from as1.png with a custom width, height and padding, then shows the selected system facts beside it.',
}
