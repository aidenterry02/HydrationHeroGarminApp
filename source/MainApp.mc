import Toybox.Application;
import Toybox.Lang;
import Toybox.Position;
import Toybox.Sensor;
import Toybox.Timer;
import Toybox.WatchUi;

class MainApp extends Application.AppBase {
    private var _view as MainView?;
    private var _gotFix as Boolean = false;
    private var _gpsWatchdog as Timer.Timer?;

    // If the multi-satellite setting hasn't produced a live fix by then, fall back to plain GPS.
    const GPS_FALLBACK_MS = 90000;

    function initialize() {
        AppBase.initialize();
    }

    function onStart(state as Dictionary?) as Void {
        Position.enableLocationEvents(locationOptions(), method(:onPosition));
        Sensor.enableSensorEvents(method(:onSensor));
        var t = new Timer.Timer();
        t.start(method(:onGpsWatchdog), GPS_FALLBACK_MS, false);
        _gpsWatchdog = t;
    }

    function onGpsWatchdog() as Void {
        _gpsWatchdog = null;
        if (!_gotFix) {
            Position.enableLocationEvents(Position.LOCATION_DISABLE, method(:onPosition));
            Position.enableLocationEvents(Position.LOCATION_CONTINUOUS, method(:onPosition));
        }
    }

    // Ask for every satellite system the watch supports (multi-band on Pro models): faster, better fixes.
    private function locationOptions() {
        if (Position has :hasConfigurationSupport) {
            if (Position has :CONFIGURATION_GPS_GLONASS_GALILEO_BEIDOU_L1_L5
                    && Position.hasConfigurationSupport(Position.CONFIGURATION_GPS_GLONASS_GALILEO_BEIDOU_L1_L5)) {
                return { :acquisitionType => Position.LOCATION_CONTINUOUS,
                         :configuration => Position.CONFIGURATION_GPS_GLONASS_GALILEO_BEIDOU_L1_L5 };
            }
            if (Position has :CONFIGURATION_GPS_GLONASS_GALILEO_BEIDOU_L1
                    && Position.hasConfigurationSupport(Position.CONFIGURATION_GPS_GLONASS_GALILEO_BEIDOU_L1)) {
                return { :acquisitionType => Position.LOCATION_CONTINUOUS,
                         :configuration => Position.CONFIGURATION_GPS_GLONASS_GALILEO_BEIDOU_L1 };
            }
        }
        return Position.LOCATION_CONTINUOUS;
    }

    function onStop(state as Dictionary?) as Void {
        if (_gpsWatchdog != null) {
            (_gpsWatchdog as Timer.Timer).stop();
            _gpsWatchdog = null;
        }
        Position.enableLocationEvents(Position.LOCATION_DISABLE, method(:onPosition));
        Sensor.enableSensorEvents(null);
    }

    function getInitialView() as [WatchUi.Views] or [WatchUi.Views, WatchUi.InputDelegates] {
        var view = new MainView();
        _view = view;
        return [view, new MainDelegate(view)];
    }

    function onPosition(info as Position.Info) as Void {
        if (info.accuracy != null && info.accuracy != Position.QUALITY_NOT_AVAILABLE
                && info.accuracy != Position.QUALITY_LAST_KNOWN) {
            _gotFix = true;
        }
        if (_view != null) {
            (_view as MainView).setPosition(info);
        }
    }

    function onSensor(info as Sensor.Info) as Void {
        if (_view != null) {
            (_view as MainView).setSensor(info);
        }
    }
}
