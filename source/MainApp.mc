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
        Position.enableLocationEvents(Position.LOCATION_CONTINUOUS, method(:onPosition));
        Sensor.enableSensorEvents(method(:onSensor));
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
