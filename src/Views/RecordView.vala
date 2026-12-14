/*
 * Copyright 2018-2020 Ryo Nakano
 *           2020 Stevy THOMAS (dr_Styki) <dr_Styki@hack.i.ng>
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 *
 */

namespace Workday {

    public class RecordView : Gtk.Box {

        private Gtk.Label time_label;
        private Gtk.Button back_button;
        private uint count;
        private uint progress_hide_timeout;
        private bool pause = false;
        private int seconds;
        private int full_hours;
        private bool reveal_requested;
        private SessionRecorder session_recorder;
        private SendNotification send_notification;

        public signal void request_new_session ();
        public signal void request_window_reveal ();


        public RecordView (SendNotification send_notification) {

            Object (
                orientation: Gtk.Orientation.VERTICAL,
                spacing: 12
            );

            this.full_hours = 0;
            this.send_notification = send_notification;
        }

        construct {

            time_label = new Gtk.Label (null) {
                hexpand = true,
                justify = Gtk.Justification.CENTER
            };
            time_label.add_css_class (Granite.STYLE_CLASS_H2_LABEL);
            back_button = new Gtk.Button.with_label (_("New Session")) {
                halign = Gtk.Align.START
            };
            back_button.add_css_class (Granite.STYLE_CLASS_BACK_BUTTON);
            back_button.set_sensitive (false);
            back_button.clicked.connect (() => {
                update_badge_and_progress (false, false, (int64) 0, 0.0f);
                request_new_session ();
            });

            var label_grid = new Gtk.Grid ();
            label_grid.column_spacing = 6;
            label_grid.attach (back_button, 0, 1, 1, 1);
            label_grid.attach (time_label, 0, 2, 1, 1);

            append (label_grid);

            // Clear any progress state retained by the Dock from an earlier run.
            hide_dock_progress ();
        }

        public void set_recorder(SessionRecorder session_recorder) {
            this.session_recorder = session_recorder;
        }

        public async void trigger_stop_recording () {

            stop_count ();
        }

        public void init_count () {
            seconds = 0;
            pause = false;
            reveal_requested = false;
            show_timer_label (time_label, 0, 0, 0);
            start_count ();
        }

        private void show_timer_label (Gtk.Label label, int hours, int minutes, int seconds) {

            string trimmed_sess_name = "%.20s%s".printf (
                this.session_recorder.session_name,
                this.session_recorder.session_name.length > 20 ? "…" : "");
            string hhmm = hours > 0 ?
                "%d:%02d".printf (hours, minutes) :
                "%02d".printf (minutes);
            label.label = "<span size='15000'>%s</span>\n<span size='64000' weight='normal'>%s</span><span size='24000' weight='normal'>:%02d</span>".printf (trimmed_sess_name, hhmm, seconds);
            label.use_markup = true;
            label.margin_top = 20;
        }

        private void start_count () {
            back_button.set_sensitive (false);
            if (session_recorder.is_recording) {
                show_dock_progress ();
            } else {
                hide_dock_progress ();
            }
            // Prevent a full_hours notification from showing when resuming a session.
            this.full_hours = this.session_recorder.query_position () / 3600;
            update_badge (this.full_hours);
            count = Timeout.add_seconds (1, () => {
                stdout.printf ("On RecordView.start_count () - Timeout.add ()\n");
                int display_hours;
                int display_minutes;
                int display_seconds;

                // If the user pressed "pause", do not count this second.
                if (pause) {
                    return false;
                }

                seconds = session_recorder.query_position ();

                int show_window_after = WorkdayApp.settings.get_int ("show-window-after");
                if (!reveal_requested && show_window_after > 0 && seconds >= show_window_after) {
                    reveal_requested = true;
                    request_window_reveal ();
                }

                display_hours = seconds / 3600;
                display_minutes = (seconds % 3600) / 60;
                display_seconds = seconds % 60;

                Granite.Services.Application.set_progress.begin ((float) display_minutes / 60.0);

                show_timer_label (time_label, display_hours, display_minutes, display_seconds);

                if (display_hours > this.full_hours) {
                    this.full_hours = display_hours;
                    update_badge (this.full_hours);
                    this.send_notification.full_hours (this.full_hours);
                }

                if (!session_recorder.is_session_in_progress) {
                    hide_dock_progress ();
                    count = 0;
                    return false;
                }

                return true;
            });
        }

        public void pause_count () {
            update_badge (this.full_hours);

            pause = true;
            if (count != 0) {
                GLib.Source.remove (count);
                count = 0;
            }
            hide_dock_progress ();

            back_button.set_sensitive (true);
        }

        public void resume_count () {

            pause = false;
            start_count ();
            back_button.set_sensitive (false);
        }

        public void stop_count () {
            pause = true;
            if (count != 0) {
                GLib.Source.remove (count);
                count = 0;
            }
            this.update_badge_and_progress (false, false, (int64) 0, 0.0f);
        }

        private void update_badge_and_progress (bool badge_visibility, bool progress_visibility, int64? badge_val = null, double? progress_val = null) {
            Granite.Services.Application.set_badge_visible.begin (badge_visibility);
            if (progress_visibility) {
                show_dock_progress ();
            } else {
                hide_dock_progress ();
            }

            // Workaround: use a timeout, as setting badge/progress right
            // after visibility does not work at all.
            if (badge_val != null) {
                Timeout.add (500, () => {
                    Granite.Services.Application.set_badge.begin (badge_val);
                    return false;
                });
            }
            if (progress_val != null && progress_visibility) {
                Timeout.add (500, () => {
                    Granite.Services.Application.set_progress.begin (progress_val);
                    return false;
                });
            }
        }

        private void show_dock_progress () {
            if (progress_hide_timeout != 0) {
                GLib.Source.remove (progress_hide_timeout);
                progress_hide_timeout = 0;
            }
            Granite.Services.Application.set_progress_visible.begin (true);
        }

        private void hide_dock_progress () {
            if (progress_hide_timeout != 0) {
                GLib.Source.remove (progress_hide_timeout);
            }

            Granite.Services.Application.set_progress.begin (0.0);
            Granite.Services.Application.set_progress_visible.begin (false);

            // A progress update already queued over D-Bus can arrive after the
            // visibility update. Reassert hidden after those calls have drained.
            progress_hide_timeout = Timeout.add (500, () => {
                Granite.Services.Application.set_progress.begin (0.0);
                Granite.Services.Application.set_progress_visible.begin (false);
                progress_hide_timeout = 0;
                return false;
            });
        }

        private void update_badge (int completed_hours) {
            if (completed_hours <= 0) {
                Granite.Services.Application.set_badge_visible.begin (false);
                return;
            }

            // Send the count before making it visible so the Dock never renders a
            // visible zero as an unspecified/attention badge.
            Granite.Services.Application.set_badge.begin ((int64) completed_hours);
            Granite.Services.Application.set_badge_visible.begin (true);
        }
    }
}
