using Gtk;
using Adw;
using Gst;

public class KissRadioApp : Adw.Application {
    private Gst.Element playbin;
    private uint bus_watch_id = 0;

    private Gtk.Button play_button;
    private Gtk.Image play_button_icon;
    private Gtk.Label play_button_label;
    private Gtk.Label status_label;
    private Gtk.Label song_label;
    private Gtk.Scale volume_scale;
    private Gtk.Image volume_icon;
    private Adw.ApplicationWindow window;

    private MprisRoot? mpris_root;
    private MprisPlayer? mpris_player;
    private uint dbus_owner_id = 0;

    private double saved_volume = 0.8;
    private double pre_mute_volume = 0.8;
    private uint save_timeout_id = 0;

    // Proměnné pro automatické znovupřipojení (Auto-Reconnect)
    private bool user_wants_playing = false;
    private uint reconnect_timeout_id = 0;
    private int reconnect_attempt = 0;
    private int reconnect_countdown = 0;

    public bool is_playing { get; private set; default = false; }
    public string current_title { get; private set; default = "Živé vysílání"; }
    public string current_artist { get; private set; default = "Rádio Kiss"; }

    private const string STREAM_URL = "https://icecast4." + "play.cz/kiss128.mp3";

    public KissRadioApp () {
        GLib.Object (
            application_id: "cz.jirka.KissRadio",
            flags: ApplicationFlags.DEFAULT_FLAGS
        );
    }

    private string get_config_path () {
        return Path.build_filename (Environment.get_user_config_dir (), "kiss-radio", "volume.conf");
    }

    private void load_saved_volume () {
        try {
            string path = get_config_path ();
            if (FileUtils.test (path, FileTest.EXISTS)) {
                string content;
                FileUtils.get_contents (path, out content);
                double parsed = double.parse (content.strip ().replace (",", "."));
                if (parsed >= 0.0 && parsed <= 1.0) {
                    saved_volume = parsed;
                }
            }
        } catch (Error e) {
            warning ("Nelze načíst hlasitost: %s", e.message);
        }
    }

    private void save_volume_now (double val) {
        try {
            string path = get_config_path ();
            DirUtils.create_with_parents (Path.get_dirname (path), 0755);
            char buf[double.DTOSTR_BUF_SIZE];
            FileUtils.set_contents (path, val.format (buf, "%.2f") + "\n");
        } catch (Error e) {
            warning ("Nelze uložit hlasitost: %s", e.message);
        }
    }

    private void schedule_save_volume (double val) {
        if (save_timeout_id != 0) {
            Source.remove (save_timeout_id);
        }
        save_timeout_id = Timeout.add (500, () => {
            save_volume_now (val);
            save_timeout_id = 0;
            return Source.REMOVE;
        });
    }

    private void cancel_reconnect () {
        if (reconnect_timeout_id != 0) {
            Source.remove (reconnect_timeout_id);
            reconnect_timeout_id = 0;
        }
        reconnect_countdown = 0;
    }

    private void schedule_reconnect () {
        if (!user_wants_playing) return;
        cancel_reconnect ();

        // Exponenciální prodleva: 3s, 6s, 12s, 24s, max 30s
        int shift = reconnect_attempt.clamp (0, 3);
        int delay = (3 * (1 << shift)).clamp (3, 30);
        reconnect_attempt++;
        reconnect_countdown = delay;

        status_label.label = @"Výpadek spojení – další pokus za $reconnect_countdown s…";

        reconnect_timeout_id = Timeout.add_seconds (1, () => {
            if (!user_wants_playing) {
                reconnect_timeout_id = 0;
                return Source.REMOVE;
            }

            reconnect_countdown--;
            if (reconnect_countdown > 0) {
                status_label.label = @"Výpadek spojení – další pokus za $reconnect_countdown s…";
                return Source.CONTINUE;
            }

            reconnect_timeout_id = 0;
            status_label.label = @"Znovupřipojování (pokus $reconnect_attempt)…";
            playbin.set_state (Gst.State.NULL);
            playbin.set_state (Gst.State.PLAYING);
            return Source.REMOVE;
        });
    }

    protected override void activate () {
        if (window != null) {
            window.present ();
            return;
        }

        load_saved_volume ();

        playbin = Gst.ElementFactory.make ("playbin", "player");
        if (playbin != null) {
            playbin.set ("uri", STREAM_URL);
            playbin.set ("volume", saved_volume);
            var bus = playbin.get_bus ();
            bus_watch_id = bus.add_watch (Priority.DEFAULT, on_bus_message);
        }

        setup_mpris ();

        window = new Adw.ApplicationWindow (this);
        window.title = "Rádio Kiss";
        window.set_icon_name ("cz.jirka.KissRadio");
        window.set_default_size (460, 400);

        var scroll_ctrl = new Gtk.EventControllerScroll (
            Gtk.EventControllerScrollFlags.VERTICAL | Gtk.EventControllerScrollFlags.DISCRETE
        );
        scroll_ctrl.propagation_phase = Gtk.PropagationPhase.CAPTURE;
        scroll_ctrl.scroll.connect ((dx, dy) => {
            if (dy == 0) return false;
            double step = (dy < 0) ? 0.05 : -0.05;
            set_volume (get_volume () + step);
            return true;
        });
        ((Gtk.Widget) window).add_controller (scroll_ctrl);

        var key_ctrl = new Gtk.EventControllerKey ();
        key_ctrl.key_pressed.connect ((keyval, keycode, state) => {
            if (keyval == Gdk.Key.space) {
                toggle_playback ();
                return true;
            } else if (keyval == Gdk.Key.Up) {
                set_volume (get_volume () + 0.05);
                return true;
            } else if (keyval == Gdk.Key.Down) {
                set_volume (get_volume () - 0.05);
                return true;
            } else if (keyval == Gdk.Key.m || keyval == Gdk.Key.M) {
                double cur = get_volume ();
                if (cur > 0.01) {
                    pre_mute_volume = cur;
                    set_volume (0.0);
                } else {
                    set_volume (pre_mute_volume > 0.01 ? pre_mute_volume : 0.5);
                }
                return true;
            }
            return false;
        });
        ((Gtk.Widget) window).add_controller (key_ctrl);

        var toolbar_view = new Adw.ToolbarView ();
        var header_bar = new Adw.HeaderBar ();
        toolbar_view.add_top_bar (header_bar);

        var content_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 16);
        content_box.margin_top = 20;
        content_box.margin_bottom = 28;
        content_box.margin_start = 24;
        content_box.margin_end = 24;
        content_box.valign = Gtk.Align.CENTER;
        content_box.halign = Gtk.Align.CENTER;

        var logo_picture = new Gtk.Picture.for_resource ("/cz/jirka/KissRadio/logo.svg");
        logo_picture.can_shrink = true;
        logo_picture.content_fit = Gtk.ContentFit.CONTAIN;
        logo_picture.vexpand = true;
        logo_picture.hexpand = true;
        logo_picture.set_size_request (240, 140);

        song_label = new Gtk.Label ("");
        song_label.add_css_class ("title-4");
        song_label.wrap = true;
        song_label.justify = Gtk.Justification.CENTER;
        song_label.max_width_chars = 45;
        song_label.visible = false;

        status_label = new Gtk.Label ("Připraveno k poslechu");
        status_label.add_css_class ("dim-label");

        play_button = new Gtk.Button ();
        var btn_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 8);
        btn_box.halign = Gtk.Align.CENTER;
        play_button_icon = new Gtk.Image.from_icon_name ("media-playback-start-symbolic");
        play_button_label = new Gtk.Label ("Přehrát");
        play_button_label.add_css_class ("title-4");
        btn_box.append (play_button_icon);
        btn_box.append (play_button_label);
        play_button.set_child (btn_box);

        update_button_ui (false);
        play_button.add_css_class ("pill");
        play_button.halign = Gtk.Align.CENTER;
        play_button.set_size_request (180, 50);
        play_button.clicked.connect (toggle_playback);

        var volume_box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 10);
        volume_box.halign = Gtk.Align.CENTER;
        volume_box.margin_top = 6;

        volume_icon = new Gtk.Image.from_icon_name ("audio-volume-high-symbolic");
        volume_icon.add_css_class ("dim-label");

        volume_scale = new Gtk.Scale.with_range (Gtk.Orientation.HORIZONTAL, 0.0, 1.0, 0.05);
        volume_scale.set_increments (0.05, 0.05);
        volume_scale.set_value (saved_volume);
        volume_scale.set_size_request (180, -1);
        volume_scale.draw_value = false;
        volume_scale.tooltip_text = "Hlasitost přehrávače (lze měnit i kolečkem myši)";
        volume_scale.value_changed.connect (() => {
            set_volume (volume_scale.get_value ());
        });

        volume_box.append (volume_icon);
        volume_box.append (volume_scale);

        content_box.append (logo_picture);
        content_box.append (song_label);
        content_box.append (status_label);
        content_box.append (play_button);
        content_box.append (volume_box);

        toolbar_view.set_content (content_box);
        window.set_content (toolbar_view);
        update_volume_icon (saved_volume);

        window.close_request.connect (() => {
            cancel_reconnect ();
            if (save_timeout_id != 0) {
                Source.remove (save_timeout_id);
                save_timeout_id = 0;
                save_volume_now (get_volume ());
            }
            if (bus_watch_id != 0) {
                Source.remove (bus_watch_id);
                bus_watch_id = 0;
            }
            if (playbin != null) {
                playbin.set_state (Gst.State.NULL);
            }
            if (dbus_owner_id != 0) {
                GLib.Bus.unown_name (dbus_owner_id);
                dbus_owner_id = 0;
            }
            return false;
        });

        window.present ();
    }

    private void setup_mpris () {
        dbus_owner_id = GLib.Bus.own_name (
            BusType.SESSION,
            "org.mpris.MediaPlayer2.KissRadio",
            BusNameOwnerFlags.NONE,
            (conn) => {
                try {
                    mpris_root = new MprisRoot (this);
                    mpris_player = new MprisPlayer (this, conn);
                    conn.register_object ("/org/mpris/MediaPlayer2", mpris_root);
                    conn.register_object ("/org/mpris/MediaPlayer2", mpris_player);
                } catch (Error e) {
                    warning ("Chyba registrace MPRIS: %s", e.message);
                }
            },
            () => {},
            () => {}
        );
    }

    public double get_volume () {
        return volume_scale != null ? volume_scale.get_value () : saved_volume;
    }

    private void update_volume_icon (double clamped) {
        if (volume_icon == null) return;
        if (clamped <= 0.01) {
            volume_icon.icon_name = "audio-volume-muted-symbolic";
        } else if (clamped < 0.35) {
            volume_icon.icon_name = "audio-volume-low-symbolic";
        } else if (clamped < 0.70) {
            volume_icon.icon_name = "audio-volume-medium-symbolic";
        } else {
            volume_icon.icon_name = "audio-volume-high-symbolic";
        }
    }

    public void set_volume (double val) {
        double clamped = val.clamp (0.0, 1.0);
        if (playbin != null) {
            playbin.set ("volume", clamped);
        }
        if (volume_scale != null && Math.fabs (volume_scale.get_value () - clamped) > 0.001) {
            volume_scale.set_value (clamped);
        }
        update_volume_icon (clamped);
        schedule_save_volume (clamped);
        if (mpris_player != null) {
            mpris_player.notify_volume_changed ();
        }
    }

    public void toggle_playback () {
        set_playing (!user_wants_playing);
    }

    public void set_playing (bool play) {
        if (playbin == null) {
            status_label.label = "Chyba: GStreamer není dostupný.";
            return;
        }

        if (play && !user_wants_playing) {
            user_wants_playing = true;
            reconnect_attempt = 0;
            cancel_reconnect ();
            status_label.label = "Připojování ke streamu...";
            playbin.set_state (Gst.State.PLAYING);
            is_playing = true;
            update_button_ui (true);
        } else if (!play && user_wants_playing) {
            user_wants_playing = false;
            reconnect_attempt = 0;
            cancel_reconnect ();
            playbin.set_state (Gst.State.NULL);
            is_playing = false;
            status_label.label = "Zastaveno";
            song_label.visible = false;
            song_label.label = "";
            current_title = "Živé vysílání";
            current_artist = "Rádio Kiss";
            update_button_ui (false);
        }

        if (mpris_player != null) {
            mpris_player.notify_state_changed ();
        }
    }

    private void update_button_ui (bool playing) {
        play_button_icon.icon_name = playing ? "media-playback-stop-symbolic" : "media-playback-start-symbolic";
        play_button_label.label = playing ? "Zastavit" : "Přehrát";

        if (playing) {
            play_button.remove_css_class ("suggested-action");
            play_button.add_css_class ("destructive-action");
        } else {
            play_button.remove_css_class ("destructive-action");
            play_button.add_css_class ("suggested-action");
        }
    }

    private bool on_bus_message (Gst.Bus bus, Gst.Message msg) {
        switch (msg.type) {
            case Gst.MessageType.TAG:
                Gst.TagList tags;
                msg.parse_tag (out tags);
                string? title = null;
                string? artist = null;

                tags.get_string (Gst.Tags.TITLE, out title);
                tags.get_string (Gst.Tags.ARTIST, out artist);

                if (title != null && title.strip () != "") {
                    string clean_title = title.strip ();

                    if (artist != null && artist.strip () != "") {
                        current_artist = artist.strip ();
                        current_title = clean_title;
                    } else if (clean_title.contains (" - ")) {
                        var parts = clean_title.split (" - ", 2);
                        current_artist = parts[0].strip ();
                        current_title = parts[1].strip ();
                    } else {
                        current_artist = "Rádio Kiss";
                        current_title = clean_title;
                    }

                    string display_text = (current_artist != "Rádio Kiss")
                        ? @"$current_artist – $current_title"
                        : current_title;

                    song_label.label = "♪ " + display_text;
                    song_label.visible = true;

                    if (mpris_player != null) {
                        mpris_player.notify_state_changed ();
                    }
                }
                break;

            case Gst.MessageType.ERROR:
                GLib.Error err;
                string debug;
                msg.parse_error (out err, out debug);
                playbin.set_state (Gst.State.NULL);
                song_label.visible = false;

                if (user_wants_playing) {
                    is_playing = false;
                    if (mpris_player != null) {
                        mpris_player.notify_state_changed ();
                    }
                    schedule_reconnect ();
                } else {
                    status_label.label = "Chyba přehrávání: " + err.message;
                    is_playing = false;
                    update_button_ui (false);
                    if (mpris_player != null) {
                        mpris_player.notify_state_changed ();
                    }
                }
                break;

            case Gst.MessageType.EOS:
                // Živý stream by neměl skončit; pokud skončí, zkusíme se znovu připojit
                playbin.set_state (Gst.State.NULL);
                song_label.visible = false;
                if (user_wants_playing) {
                    is_playing = false;
                    if (mpris_player != null) {
                        mpris_player.notify_state_changed ();
                    }
                    schedule_reconnect ();
                }
                break;

            case Gst.MessageType.STATE_CHANGED:
                if (msg.src == playbin) {
                    Gst.State old_state, new_state, pending;
                    msg.parse_state_changed (out old_state, out new_state, out pending);
                    if (new_state == Gst.State.PLAYING && user_wants_playing) {
                        reconnect_attempt = 0;
                        cancel_reconnect ();
                        is_playing = true;
                        status_label.label = "Hraje Rádio Kiss (Živě)";
                        update_button_ui (true);
                        if (mpris_player != null) {
                            mpris_player.notify_state_changed ();
                        }
                    }
                }
                break;

            default:
                break;
        }
        return true;
    }

    public static int main (string[] args) {
        Gst.init (ref args);
        var app = new KissRadioApp ();
        return app.run (args);
    }
}
