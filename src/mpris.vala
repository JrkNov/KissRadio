using GLib;

[DBus (name = "org.mpris.MediaPlayer2")]
public class MprisRoot : Object {
    private unowned KissRadioApp app;

    public MprisRoot (KissRadioApp app) {
        this.app = app;
    }

    public bool can_quit { get { return true; } }
    public bool can_raise { get { return true; } }
    public bool has_track_list { get { return false; } }
    public string identity { owned get { return "Rádio Kiss"; } }
    public string desktop_entry { owned get { return "cz.jirka.KissRadio"; } }
    public string[] supported_uri_schemes { owned get { return { "http", "https" }; } }
    public string[] supported_mime_types { owned get { return { "audio/mpeg", "audio/mp3" }; } }

    public void raise () throws Error {
        app.activate ();
    }

    public void quit () throws Error {
        app.quit ();
    }
}

[DBus (name = "org.mpris.MediaPlayer2.Player")]
public class MprisPlayer : Object {
    private unowned KissRadioApp app;
    private DBusConnection conn;

    public MprisPlayer (KissRadioApp app, DBusConnection conn) {
        this.app = app;
        this.conn = conn;
    }

    public string playback_status {
        owned get { return app.is_playing ? "Playing" : "Stopped"; }
    }

    public double rate { get { return 1.0; } set {} }
    public double minimum_rate { get { return 1.0; } }
    public double maximum_rate { get { return 1.0; } }
    public bool can_go_next { get { return false; } }
    public bool can_go_previous { get { return false; } }
    public bool can_play { get { return true; } }
    public bool can_pause { get { return true; } }
    public bool can_seek { get { return false; } }
    public bool can_control { get { return true; } }

    public double volume {
        get { return app.get_volume (); }
        set { app.set_volume (value); }
    }

    public HashTable<string, Variant> metadata {
        owned get {
            var table = new HashTable<string, Variant> (str_hash, str_equal);
            table.insert ("mpris:trackid", new Variant.object_path ("/org/mpris/MediaPlayer2/Track/1"));
            table.insert ("xesam:title", new Variant.string (app.current_title));
            table.insert ("xesam:artist", new Variant.strv ({ app.current_artist }));
            table.insert ("mpris:artUrl", new Variant.string ("file:///usr/share/icons/hicolor/scalable/apps/cz.jirka.KissRadio.svg"));
            return table;
        }
    }

    public void next () throws Error {}
    public void previous () throws Error {}
    public void pause () throws Error { app.set_playing (false); }
    public void play_pause () throws Error { app.toggle_playback (); }
    public void stop () throws Error { app.set_playing (false); }
    public void play () throws Error { app.set_playing (true); }
    public void seek (int64 offset) throws Error {}
    public void set_position (ObjectPath track_id, int64 position) throws Error {}
    public void open_uri (string uri) throws Error {}

    [DBus (visible = false)]
    private Variant build_metadata_variant () {
        var b = new VariantBuilder (new VariantType ("a{sv}"));
        b.add ("{sv}", "mpris:trackid", new Variant.object_path ("/org/mpris/MediaPlayer2/Track/1"));
        b.add ("{sv}", "xesam:title", new Variant.string (app.current_title));
        b.add ("{sv}", "xesam:artist", new Variant.strv ({ app.current_artist }));
        b.add ("{sv}", "mpris:artUrl", new Variant.string ("file:///usr/share/icons/hicolor/scalable/apps/cz.jirka.KissRadio.svg"));
        return b.end ();
    }

    [DBus (visible = false)]
    public void notify_state_changed () {
        var builder = new VariantBuilder (new VariantType ("a{sv}"));
        builder.add ("{sv}", "PlaybackStatus", new Variant.string (playback_status));
        builder.add ("{sv}", "Metadata", build_metadata_variant ());
        emit_properties_changed (builder.end ());
    }

    [DBus (visible = false)]
    public void notify_volume_changed () {
        var builder = new VariantBuilder (new VariantType ("a{sv}"));
        builder.add ("{sv}", "Volume", new Variant.double (volume));
        emit_properties_changed (builder.end ());
    }

    private void emit_properties_changed (Variant changed_dict) {
        try {
            var empty_strv = new VariantBuilder (new VariantType ("as"));
            conn.emit_signal (
                null,
                "/org/mpris/MediaPlayer2",
                "org.freedesktop.DBus.Properties",
                "PropertiesChanged",
                new Variant ("(s@a{sv}@as)", "org.mpris.MediaPlayer2.Player", changed_dict, empty_strv.end ())
            );
        } catch (Error e) {
            warning ("MPRIS signal error: %s", e.message);
        }
    }
}
