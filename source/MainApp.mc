import Toybox.Application;
import Toybox.Lang;
import Toybox.Position;
import Toybox.Sensor;
import Toybox.WatchUi;

class MainApp extends Application.AppBase {
    private var _view as MainView?;

    function initialize() {
        AppBase.initialize();
    }

    function onStart(state as Dictionary?) as Void {
        Position.enableLocationEvents(locationOptions(), method(:onPosition));
        Sensor.enableSensorEvents(method(:onSensor));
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
        Position.enableLocationEvents(Position.LOCATION_DISABLE, method(:onPosition));
        Sensor.enableSensorEvents(null);
    }

    function getInitialView() as [WatchUi.Views] or [WatchUi.Views, WatchUi.InputDelegates] {
        var view = new MainView();
        _view = view;
        return [view, new MainDelegate(view)];
    }

    function onPosition(info as Position.Info) as Void {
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
