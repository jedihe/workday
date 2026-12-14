/*
 * Copyright (c) 2020 Stevy THOMAS (dr_Styki) <dr_Styki@hack.i.ng>
 *                         (https://github.com/dr-Styki/ScreenRec)
 *
 * Copyright (c) 2018 mohelm97 (https://github.com/mohelm97/ScreenRecorder)
 *
 * This program is free software; you can redistribute it and/or
 * modify it under the terms of the GNU General Public
 * License as published by the Free Software Foundation; either
 * version 2 of the License, or (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
 * General Public License for more details.
 *
 * You should have received a copy of the GNU General Public
 * License along with this program; if not, write to the
 * Free Software Foundation, Inc., 51 Franklin Street, Fifth Floor,
 * Boston, MA 02110-1301 USA
 *
 * Authored by: Mohammed ALMadhoun <mohelm97@gmail.com>
 */

namespace Workday {

    public class WorkdayApp : Gtk.Application {
        
        public static GLib.Settings settings;
        private ScreenrecorderWindow? window = null;

        private bool screen = false;
        private bool win = false;
        private bool area = false;

        public const string SAVE_FOLDER = _("Workday");

        public WorkdayApp () {
            Object (
                application_id: "com.github.jedihe.workday",
                flags: ApplicationFlags.FLAGS_NONE
            );
        }
        
        construct {

            flags |= ApplicationFlags.HANDLES_COMMAND_LINE;

            add_main_option ("window", 'w', OptionFlags.NONE, OptionArg.NONE, _("Capture active window"), null);
            add_main_option ("area", 'r', OptionFlags.NONE, OptionArg.NONE, _("Capture area"), null);
            add_main_option ("screen", 's', OptionFlags.NONE, OptionArg.NONE, _("Capture the whole screen"), null);
            add_main_option ("open-sessions-folder", '\0', OptionFlags.NONE, OptionArg.NONE, _("Open Sessions Folder"), null);
            add_main_option ("toggle-pause", '\0', OptionFlags.NONE, OptionArg.NONE, _("Pause or resume the active recording"), null);
            add_main_option ("stop", '\0', OptionFlags.NONE, OptionArg.NONE, _("Stop or cancel the active recording"), null);

            settings = new GLib.Settings ("com.github.jedihe.workday");
            register_actions ();
        }

        protected override int handle_local_options (GLib.VariantDict options) {
            string? action_name = null;
            if (options.contains ("toggle-pause")) {
                action_name = "toggle-pause";
            } else if (options.contains ("stop")) {
                action_name = "stop";
            }

            if (action_name == null) {
                return -1;
            }

            try {
                register ();
                activate_action (action_name, null);
                return 0;
            } catch (Error e) {
                warning ("Failed to activate %s: %s", action_name, e.message);
                return 1;
            }
        }

        protected override void startup () {
            base.startup ();

            var display = Gdk.Display.get_default ();
            if (display != null) {
                weak Gtk.IconTheme default_theme = Gtk.IconTheme.get_for_display (display);
                default_theme.add_resource_path ("/com/github/jedihe/workday");
            }

            var granite_settings = Granite.Settings.get_default ();
            var gtk_settings = Gtk.Settings.get_default ();

            gtk_settings.gtk_application_prefer_dark_theme = granite_settings.prefers_color_scheme == Granite.Settings.ColorScheme.DARK;

            granite_settings.notify["prefers-color-scheme"].connect (() => {
                gtk_settings.gtk_application_prefer_dark_theme = granite_settings.prefers_color_scheme == Granite.Settings.ColorScheme.DARK;
            });
        }

        protected override int command_line (GLib.ApplicationCommandLine command_line) {
            var command_options = command_line.get_options_dict ();

            if (command_options.contains ("open-sessions-folder")) {
                open_sessions_directory ();
                return 0;
            }

            screen = command_options.contains ("screen");
            win = command_options.contains ("window");
            area = command_options.contains ("area");
            activate ();
            return 0;
        }

        protected override void activate () {

            if (window != null) {

                window.present ();
                return;

            } else {

                var provider = new Gtk.CssProvider ();
                provider.load_from_resource ("/com/github/jedihe/workday/stylesheet.css");
                var display = Gdk.Display.get_default ();
                if (display != null) {
                    Gtk.StyleContext.add_provider_for_display (
                        display,
                        provider,
                        Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
                    );
                }

                var current_window = new ScreenrecorderWindow (this);
                current_window.add_css_class ("rounded");
                current_window.present ();
                window = current_window;
                if (screen || area || win) {
                    
                    current_window.minimize ();
                    set_capture_type (current_window);
                    current_window.autostart ();
                }
            }
        }

        private void register_actions () {
            var open_sessions_folder_action = new SimpleAction ("open-sessions-folder", null);
            open_sessions_folder_action.activate.connect (() => {
                open_sessions_directory ();
            });
            add_action (open_sessions_folder_action);

            var toggle_pause_action = new SimpleAction ("toggle-pause", null);
            toggle_pause_action.activate.connect (() => {
                if (window != null) {
                    window.toggle_pause_resume ();
                }
            });
            add_action (toggle_pause_action);

            var stop_action = new SimpleAction ("stop", null);
            stop_action.activate.connect (() => {
                if (window != null) {
                    window.stop_or_cancel (true);
                }
            });
            add_action (stop_action);
        }

        private static string get_sessions_directory () {
            return Path.build_filename (
                Environment.get_user_special_dir (UserDirectory.VIDEOS),
                SAVE_FOLDER
            );
        }

        private static void open_sessions_directory () {
            string path = get_sessions_directory ();
            create_dir_if_missing (path);

            try {
                string[] argv = {
                    "io.elementary.files",
                    "--tab",
                    path
                };
                new GLib.Subprocess.newv (argv, GLib.SubprocessFlags.NONE);
            } catch (Error e) {
                GLib.warning ("Failed to open sessions folder: %s", e.message);
            }
        }

        public static int main (string[] args) {

            Gst.init (ref args);
            Gst.Debug.set_active(true);

            var app = new WorkdayApp ();
            return app.run (args);
        }

        public static void create_dir_if_missing (string path) {
            if (!File.new_for_path (path).query_exists ()) {
                try {
                    File file = File.new_for_path (path);
                    file.make_directory ();
                } catch (Error e) {
                    debug (e.message);
                }
            }
        }

        public static bool is_wayland_session () {
            string? session_type = Environment.get_variable ("XDG_SESSION_TYPE");
            if (session_type != null && session_type.down () == "wayland") {
                return true;
            }

            return Environment.get_variable ("WAYLAND_DISPLAY") != null;
        }

        private void reset_cmd_line_options () {
            screen = false;
            win = false;
            area = false;
        }

        private void set_capture_type (ScreenrecorderWindow winapp) {

            if (screen) {
                winapp.set_capture_type (1);
            }
            else if (win) {
                winapp.set_capture_type (2);
            }
            else if (area) {
                winapp.set_capture_type (3);
            }
            reset_cmd_line_options ();
        }
    }
}
