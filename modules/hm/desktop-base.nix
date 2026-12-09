_:
{
  flake.modules.homeManager.desktop-base = { inputs, pkgs, lib, config, osConfig, ... }:
    let
      mkMenu = menu:
        let
          configFile = pkgs.writeText "config.yaml"
            (lib.generators.toYAML { } {
              anchor = "bottom-right";
              inherit menu;
            });
        in
        pkgs.writeShellScriptBin "my-menu" ''
          exec ${lib.getExe pkgs.wlr-which-key} ${configFile}
        '';
      inherit (inputs.niri-float-sticky.packages.${pkgs.stdenv.hostPlatform.system}) niri-float-sticky;
      niri = lib.getExe config.wayland.windowManager.niri.package;
      xargs = lib.getExe' pkgs.findutils "xargs";
      jq = lib.getExe pkgs.jq;
      focus-urgent = pkgs.writeShellScriptBin "focus-urgent" ''
        ${niri} msg -j event-stream | \
          ${jq} --unbuffered -r '.WindowUrgencyChanged | select(. != null) | .id' | \
          ${xargs} -I{} ${niri} msg action focus-window --id {} && ${niri} msg unset-window-urgent --id {}
      '';
      neru = lib.getExe osConfig.services.neru.package;
      launcher = config.custom.desktop.passwordLauncher;
      shell = config.custom.desktop.shell;
      jsonFormat = pkgs.formats.json { };
    in
    {
      imports = [
        inputs.wayland-pipewire-idle-inhibit.homeModules.default
      ];

      # Declared here, not in desktop.nix: this module *reads* the option, so a
      # consumer importing desktop-base without `desktop` still evaluates.
      # (`desktop` imports this module, never the other way round.)
      options.custom.desktop.passwordLauncher = {
        package = lib.mkOption {
          type = lib.types.nullOr lib.types.package;
          default = pkgs.rofi-rbw;
          defaultText = lib.literalExpression "pkgs.rofi-rbw";
          description = "Password launcher to install; null installs none.";
        };
        command = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = "rofi-rbw";
          description = "Command bound to Mod+P; null leaves Mod+P unbound.";
        };
      };

      # Dux Shell (formerly DankMaterialShell) from nixpkgs. Home Manager has no
      # module for it, so the package, user service and JSON config live here.
      options.custom.desktop.shell = {
        package = lib.mkPackageOption pkgs "dux-shell" { };
        settings = lib.mkOption {
          inherit (jsonFormat) type;
          default = { };
          description = "Written to ~/.config/dms/settings.json.";
        };
        session = lib.mkOption {
          inherit (jsonFormat) type;
          default = { };
          description = "Written to ~/.local/state/dms/session.json.";
        };
      };

      config = {
        home.packages = with pkgs; [
          wtype
          nautilus
          satty
          shell.package
          quickshell
          matugen
          cava
          khal
        ] ++ lib.optional (launcher.package != null) launcher.package;

        # Official Home Manager module; `settings` is a freeform KDL tree.
        # Repeated nodes (spawn-at-startup, window-rule, layer-rule, workspace)
        # go through `_children`, a list, so other modules' entries concatenate.
        wayland.windowManager.niri = {
          enable = true;
          settings = {
            environment = {
              DMS_SCREENSHOT_EDITOR = "satty";
              GDK_BACKEND = "wayland,x11";
            };
            input = {
              keyboard.xkb = {
                layout = "us";
                options = "compose:ralt,caps:swapescape";
              };
              touchpad = {
                tap = { };
                dwt = { };
                natural-scroll = { };
              };
            };
            cursor = {
              hide-when-typing = { };
              xcursor-theme = config.stylix.cursor.name;
              xcursor-size = config.stylix.cursor.size;
              hide-after-inactive-ms = 1000;
            };
            hotkey-overlay.skip-at-startup = { };
            layout = {
              gaps = 10;
              center-focused-column = "never";
              always-center-single-column = { };
              default-column-width.proportion = 0.5;
              focus-ring.off = { };
              border = {
                on = { };
                width = 2;
                active-color = "#${config.lib.stylix.colors.base0D}";
                inactive-color = "#${config.lib.stylix.colors.base03}";
              };
              shadow = {
                on = lib.mkDefault { };
                softness = 30;
                color = "#00000070";
                spread = 5;
                offset._props = { x = 5; y = 5; };
              };
              background-color = "transparent";
            };
            prefer-no-csd = { };
            screenshot-path = "~/Pictures/Screenshots/Screenshot from %Y-%m-%d %H-%M-%S.png";
            animations = { };

            _children = [
              { spawn-at-startup = [ (lib.getExe niri-float-sticky) "-app-id" ''^mpv$'' "-app-id" ''^it\.catboy\.ripdrag$'' ]; }
              { spawn-at-startup = [ (lib.getExe focus-urgent) ]; }

              {
                layer-rule._children = [
                  { match._props.namespace = "^notifications$"; }
                  { block-out-from = "screen-capture"; }
                ];
              }
              {
                layer-rule._children = [
                  { match._props.namespace = "^rofi$"; }
                  { block-out-from = "screen-capture"; }
                  { opacity = 0.85; }
                ];
              }
              {
                layer-rule._children = [
                  { match._props.namespace = "^dms:bar$"; }
                  { match._props.namespace = "^dms:clipboard$"; }
                  { block-out-from = "screen-capture"; }
                  { opacity = 0.85; }
                ];
              }
              {
                layer-rule._children = [
                  { match._props.namespace = "^quickshell$"; }
                  { place-within-backdrop = true; }
                ];
              }
              {
                layer-rule._children = [
                  { match._props.namespace = "dms:blurwallpaper"; }
                  { place-within-backdrop = true; }
                ];
              }

              {
                window-rule._children = [
                  { match._props.app-id = ''^org\.keepassxc\.KeePassXC$''; }
                  { match._props.app-id = ''^org\.gnome\.World\.Secrets$''; }
                  { match._props.app-id = ''^mpv$''; }
                  { match._props.app-id = ''^signal$''; }
                  { block-out-from = "screencast"; }
                ];
              }
              {
                window-rule._children = [
                  { match._props.app-id = ''^mpv$''; }
                  { open-floating = true; }
                  { default-floating-position._props = { relative-to = "bottom-right"; x = 50; y = 50; }; }
                  { default-column-width.fixed = 640; }
                  { default-window-height.fixed = 360; }
                  { opacity = 0.85; }
                ];
              }
            ];

            binds =
              let
                dms-ipc = args: [ "dms" "ipc" "call" ] ++ args;
                lockedOk = { allow-when-locked = true; };
              in
              {
                "Mod+Shift+Slash".show-hotkey-overlay = { };
                "Mod+Return".spawn = [ "foot" ];
                "Mod+D".spawn = [ "rofi" "-show" "combi" "-modes" "combi" "-combi-modes" "drun,run,window" ];

                "Super+Alt+L".spawn = dms-ipc [ "lock" "lock" ];

                "XF86AudioRaiseVolume" = { _props = lockedOk; spawn = dms-ipc [ "audio" "increment" "5" ]; };
                "XF86AudioLowerVolume" = { _props = lockedOk; spawn = dms-ipc [ "audio" "decrement" "5" ]; };
                "XF86AudioMute" = { _props = lockedOk; spawn = dms-ipc [ "audio" "mute" ]; };
                "XF86AudioMicMute" = { _props = lockedOk; spawn = dms-ipc [ "audio" "micmute" ]; };
                "XF86AudioPlay" = { _props = lockedOk; spawn = dms-ipc [ "mpris" "playPause" ]; };
                "XF86AudioNext" = { _props = lockedOk; spawn = dms-ipc [ "mpris" "next" ]; };
                "XF86AudioPrev" = { _props = lockedOk; spawn = dms-ipc [ "mpris" "previous" ]; };
                "XF86MonBrightnessUp" = { _props = lockedOk; spawn = dms-ipc [ "brightness" "increment" "5" "" ]; };
                "XF86MonBrightnessDown" = { _props = lockedOk; spawn = dms-ipc [ "brightness" "decrement" "5" "" ]; };

                "Mod+Shift+Q".close-window = { };

                "Mod+Left".focus-column-left = { };
                "Mod+Down".focus-window-down = { };
                "Mod+Up".focus-window-up = { };
                "Mod+Right".focus-column-right = { };
                "Mod+H".focus-column-left = { };
                "Mod+J".focus-window-or-workspace-down = { };
                "Mod+K".focus-window-or-workspace-up = { };
                "Mod+L".focus-column-right = { };

                "Mod+Shift+Left".move-column-left = { };
                "Mod+Shift+Down".move-window-down-or-to-workspace-down = { };
                "Mod+Shift+Up".move-window-up-or-to-workspace-up = { };
                "Mod+Shift+Right".move-column-right = { };
                "Mod+Shift+H".move-column-left = { };
                "Mod+Shift+J".move-window-down-or-to-workspace-down = { };
                "Mod+Shift+K".move-window-up-or-to-workspace-up = { };
                "Mod+Shift+L".move-column-right = { };

                "Mod+Home".focus-column-first = { };
                "Mod+End".focus-column-last = { };
                "Mod+Shift+Home".move-column-to-first = { };
                "Mod+Shift+End".move-column-to-last = { };

                "Mod+Page_Down".focus-workspace-down = { };
                "Mod+Page_Up".focus-workspace-up = { };
                "Mod+I".focus-workspace-down = { };
                "Mod+U".focus-workspace-up = { };
                "Mod+Ctrl+Page_Down".move-column-to-workspace-down = { };
                "Mod+Ctrl+Page_Up".move-column-to-workspace-up = { };
                "Mod+Ctrl+I".move-column-to-workspace-down = { };
                "Mod+Ctrl+U".move-column-to-workspace-up = { };

                "Mod+Shift+Page_Down".move-workspace-down = { };
                "Mod+Shift+Page_Up".move-workspace-up = { };
                "Mod+Shift+I".move-workspace-down = { };
                "Mod+Shift+U".move-workspace-up = { };

                "Mod+1".focus-workspace = 1;
                "Mod+2".focus-workspace = 2;
                "Mod+3".focus-workspace = 3;
                "Mod+4".focus-workspace = 4;
                "Mod+5".focus-workspace = 5;
                "Mod+6".focus-workspace = 6;
                "Mod+7".focus-workspace = 7;
                "Mod+8".focus-workspace = 8;
                "Mod+9".focus-workspace = 9;
                "Mod+Shift+1".move-column-to-workspace = 1;
                "Mod+Shift+2".move-column-to-workspace = 2;
                "Mod+Shift+3".move-column-to-workspace = 3;
                "Mod+Shift+4".move-column-to-workspace = 4;
                "Mod+Shift+5".move-column-to-workspace = 5;
                "Mod+Shift+6".move-column-to-workspace = 6;
                "Mod+Shift+7".move-column-to-workspace = 7;
                "Mod+Shift+8".move-column-to-workspace = 8;
                "Mod+Shift+9".move-column-to-workspace = 9;

                "Mod+BracketLeft".consume-or-expel-window-left = { };
                "Mod+BracketRight".consume-or-expel-window-right = { };

                "Mod+Comma".consume-window-into-column = { };
                "Mod+Period".expel-window-from-column = { };

                "Mod+R".switch-preset-column-width = { };
                "Mod+Shift+R".switch-preset-window-height = { };
                "Mod+Ctrl+R".reset-window-height = { };
                "Mod+F".maximize-column = { };
                "Mod+Shift+F".fullscreen-window = { };

                "Mod+Ctrl+F".expand-column-to-available-width = { };

                "Mod+C".center-column = { };
                "Mod+Minus".set-column-width = "-10%";
                "Mod+Equal".set-column-width = "+10%";

                "Mod+Shift+Minus".set-window-height = "-10%";
                "Mod+Shift+Equal".set-window-height = "+10%";

                "Mod+T".toggle-window-floating = { };
                "Mod+S".switch-focus-between-floating-and-tiling = { };

                "Mod+W".toggle-column-tabbed-display = { };

                "Print".spawn = dms-ipc [ "niri" "screenshot" ];
                "Ctrl+Print".spawn = dms-ipc [ "niri" "screenshotScreen" ];
                "Alt+Print".spawn = dms-ipc [ "niri" "screenshotWindow" ];

                "Mod+Escape" = {
                  _props.allow-inhibiting = false;
                  toggle-keyboard-shortcuts-inhibit = { };
                };

                "Mod+Shift+E".spawn = dms-ipc [ "powermenu" "open" ];
                "Ctrl+Alt+Delete".quit = { };

                "Mod+P" = lib.mkIf (launcher.command != null) { spawn = [ launcher.command ]; };

                "Mod+Shift+S".spawn = dms-ipc [ "niri" "screenshot" ];
                "Mod+Shift+V".spawn = dms-ipc [ "clipboard" "toggle" ];
                "Mod+E".spawn = [ "rofi" "-modi" "emoji" "-show" "emoji" ];

                "Mod+X".spawn = dms-ipc [ "notifications" "dismissAllPopups" ];

                "Mod+M".spawn = [
                  (lib.getExe (mkMenu [
                    { key = "space"; desc = "Play/Pause"; cmd = "dms ipc mpris playPause"; }
                    { key = "n"; desc = "Next"; cmd = "dms ipc mpris next"; }
                    { key = "p"; desc = "Previous"; cmd = "dms ipc mpris previous"; }
                  ]))
                ];

                "Mod+semicolon".spawn = [ neru "hints" ];
                "Mod+apostrophe".spawn = [ neru "bisect" "--cursor-selection-mode" "hold" ];
              };
          };
        };

        custom.desktop.shell = {
          settings = {
            currentThemeName = "dynamic";
            currentThemeCategory = "dynamic";
            fontFamily = config.stylix.fonts.sansSerif.name;
            monoFontFamily = config.stylix.fonts.monospace.name;
            matugenScheme = "scheme-tonal-spot";
            matugenSpec = "dms";
            barConfigs = [
              {
                id = "default";
                name = "Main Bar";
                # DMS only loads a bar with `enabled` and does not merge the
                # per-bar defaults into barConfigs from settings.json.
                enabled = true;
                position = 0;
                screenPreferences = [ "all" ];
                showOnLastDisplay = true;
                leftWidgets = [
                  {
                    id = "launcherButton";
                    launcherLogoMode = "os";
                  }
                  {
                    id = "workspaceSwitcher";
                    showOccupiedWorkspacesOnly = true;
                    showWorkspaceApps = true;
                    showWorkspaceIndex = true;
                    maxWorkspaceIcons = 5;
                    groupWorkspaceApps = false;
                    workspaceDragReorder = false;
                  }
                  "focusedWindow"
                ];
                centerWidgets = [ "music" "clock" "weather" ];
                rightWidgets = [
                  "systemTray"
                  "clipboard"
                  "cpuUsage"
                  "memUsage"
                  "notificationButton"
                  "battery"
                  "controlCenterButton"
                ];
              }
            ];
            lockBeforeSuspend = true;
            acProfileName = "2";
            acLockTimeout = 300;
            batteryProfileName = "0";
            batteryLockTimeout = 300;
            osdPowerProfileEnabled = true;
            configVersion = 42;
          };
          session = {
            wallpaperPath = "${config.stylix.image}";
            weatherLocation = "Viehhausen, 5071";
            weatherCoordinates = "47.7833407,12.9875478";
            nightModeEnabled = true;
            nightModeAutoEnabled = true;
            nightModeAutoMode = "location";
            latitude = 47.7833407;
            longitude = 12.9875478;
            configVersion = 7;
          };
        };

        xdg = {
          configFile."dms/settings.json" = lib.mkIf (shell.settings != { }) {
            source = jsonFormat.generate "settings.json" shell.settings;
          };
          stateFile."dms/session.json" = lib.mkIf (shell.session != { }) {
            source = jsonFormat.generate "session.json" shell.session;
          };
        };

        programs = {
          foot = {
            enable = true;
            settings = {
              main = {
                term = "xterm-256color";
                selection-target = "both";
              };
              scrollback = {
                lines = 10000;
              };
            };
          };

          rofi = {
            enable = true;
            plugins = [
              pkgs.rofi-emoji
            ];
          };
        };

        services = {
          wayland-pipewire-idle-inhibit = {
            enable = lib.mkDefault true;
            systemdTarget = "graphical-session.target";
            settings = {
              verbosity = "INFO";
              media_minimum_duration = 10;
              idle_inhibitor = "wayland";
              sink_whitelist = [ ];
              node_blacklist = [
                { name = "spotify"; }
                { name = "[Ss]queeze[lL]ite"; }
              ];
            };
          };

          cliphist = {
            enable = true;
            systemdTargets = "graphical-session.target";
          };

          playerctld = {
            enable = true;
          };

          kanshi = {
            systemdTarget = "graphical-session.target";
            enable = true;
          };
        };

        gtk = {
          enable = true;
        };

        stylix = {
          cursor = {
            package = pkgs.capitaine-cursors-themed;
            name = "Capitaine Cursors (Gruvbox)";
            size = 32;
          };
          icons = {
            enable = true;
            package = pkgs.adwaita-icon-theme;
            light = "Adwaita";
            dark = "Adwaita";
          };
        };

        qt = {
          enable = true;
        };

        systemd.user = {
          startServices = true;
          # Mirrors share/systemd/user/dms.service from the dux-shell package.
          services.dms = {
            Unit = {
              Description = "Dux Modular Shell (DMS)";
              PartOf = [ config.wayland.systemd.target ];
              After = [ config.wayland.systemd.target ];
              Requisite = [ config.wayland.systemd.target ];
              # Readiness waits for the tray host, so tray apps ordered after tray.target find it.
              Before = [ "tray.target" ];
            };
            Service = {
              Type = "notify";
              BusName = "org.freedesktop.Notifications";
              NotifyAccess = "main";
              Environment = [ "QS_DISABLE_CRASH_HANDLER=1" ];
              ExecStart = "${lib.getExe shell.package} run --session";
              ExecReload = "${lib.getExe' pkgs.coreutils "kill"} -USR1 $MAINPID";
              LimitNOFILE = "16384:infinity";
              Restart = "on-failure";
              RestartForceExitStatus = "TEMPFAIL";
              SuccessExitStatus = "TEMPFAIL";
              RestartSec = "1.23";
              TimeoutStartSec = "90s";
              TimeoutStopSec = "10s";
            };
            Install.WantedBy = [ config.wayland.systemd.target ];
          };
          services.polkit-gnome-authentication-agent-1 = {
            Unit = {
              Description = "polkit-gnome-authentication-agent-1";
              Wants = [ "graphical-session.target" ];
              After = [ "graphical-session.target" ];
            };
            Install = {
              WantedBy = [ "graphical-session.target" ];
            };
            Service = {
              Type = "simple";
              ExecStart = "${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1";
              Restart = "on-failure";
              RestartSec = 1;
              TimeoutStopSec = 10;
            };
          };
        };
      };
    };
}
