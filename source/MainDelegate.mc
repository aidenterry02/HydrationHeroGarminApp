import Toybox.Lang;
import Toybox.WatchUi;

// START button or a screen tap switches between water and liquor mode.
class MainDelegate extends WatchUi.BehaviorDelegate {
    private var _view as MainView;

    function initialize(view as MainView) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    function onSelect() as Boolean {
        _view.toggleMode();
        return true;
    }
}
