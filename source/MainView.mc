import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.Sensor;
import Toybox.System;
import Toybox.WatchUi;

class MainView extends WatchUi.View {
    private var _lat as Double?;
    private var _lon as Double?;
    private var _heading as Float = 0.0;   // degrees from north the watch is facing
    private var _waterMode as Boolean = true;
    private var _waterSearch as PlaceSearch;
    private var _liquorSearch as PlaceSearch;

    // Saved spots further away than this are ignored.
    const MAX_SAVED_KM = 40.0d;

    function initialize() {
        View.initialize();
        _waterSearch = new PlaceSearch(true, method(:onSearchDone));
        _liquorSearch = new PlaceSearch(false, method(:onSearchDone));
    }

    function onSearchDone() as Void {
        WatchUi.requestUpdate();
    }

    private function currentSearch() as PlaceSearch {
        return _waterMode ? _waterSearch : _liquorSearch;
    }

    function setPosition(info as Position.Info) as Void {
        if (info.accuracy == null || info.accuracy == Position.QUALITY_NOT_AVAILABLE || info.position == null) {
            return;
        }
        var deg = (info.position as Position.Location).toDegrees();
        _lat = deg[0].toDouble();
        _lon = deg[1].toDouble();
        currentSearch().update(_lat as Double, _lon as Double);
        // Fall back to GPS course over ground while moving if there is no compass reading yet.
        if (info.heading != null && info.speed != null && info.speed > 0.5) {
            _heading = Math.toDegrees(info.heading).toFloat();
        }
        WatchUi.requestUpdate();
    }

    function setSensor(info as Sensor.Info) as Void {
        if (info.heading != null) {
            _heading = Math.toDegrees(info.heading).toFloat();
            WatchUi.requestUpdate();
        }
    }

    function toggleMode() as Void {
        _waterMode = !_waterMode;
        if (_lat != null) {
            currentSearch().update(_lat as Double, _lon as Double);
        }
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();

        var accent = _waterMode ? Graphics.COLOR_BLUE : Graphics.COLOR_ORANGE;
        var modeText = WatchUi.loadResource(_waterMode ? Rez.Strings.WaterMode : Rez.Strings.LiquorMode) as String;
        dc.setColor(accent, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 0.12, Graphics.FONT_SMALL, modeText, Graphics.TEXT_JUSTIFY_CENTER);

        if (_lat == null || _lon == null) {
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, h / 2, Graphics.FONT_SMALL, WatchUi.loadResource(Rez.Strings.GettingGPS) as String,
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            drawHint(dc, cx, h);
            return;
        }

        var lat = _lat as Double;
        var lon = _lon as Double;
        var search = currentSearch();
        var saved = _waterMode ? Locations.waterSources() : Locations.liquorStores();

        // Pick the nearest of the places found online and nearby saved spots.
        var best = null as Array<Double>?;
        var bestDist = 0.0d;
        var lists = [search.getPlaces(), saved];
        for (var l = 0; l < lists.size(); l++) {
            var list = lists[l];
            for (var i = 0; i < list.size(); i++) {
                var d = Utils.haversine(lat, lon, list[i][0], list[i][1]);
                if (l == 1 && d > MAX_SAVED_KM) {
                    continue;
                }
                if (best == null || d < bestDist) {
                    bestDist = d;
                    best = list[i];
                }
            }
        }

        if (best == null) {
            var status = search.getStatus();
            var msg = Rez.Strings.Searching;
            if (status == PlaceSearch.STATUS_DONE) {
                msg = Rez.Strings.NoneNearby;
            } else if (status == PlaceSearch.STATUS_NO_PHONE) {
                msg = Rez.Strings.NoPhone;
            } else if (status == PlaceSearch.STATUS_ERROR) {
                msg = Rez.Strings.SearchFailed;
            }
            var text = WatchUi.loadResource(msg) as String;
            if (status == PlaceSearch.STATUS_ERROR) {
                text = text + "\n(" + search.getErrorCode() + ")";
            }
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, h / 2, Graphics.FONT_SMALL, text,
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            drawHint(dc, cx, h);
            return;
        }
        var target = best as Array<Double>;
        var dir = Utils.bearing(lat, lon, target[0], target[1]);

        // Compass dial with an arrow pointing at the target relative to where the watch faces.
        var cy = h * 0.5;
        var r = w * 0.22;
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawCircle(cx, cy, r);

        var a = Math.toRadians(Utils.normalizeDegrees(dir - _heading));
        var sinA = Math.sin(a);
        var cosA = Math.cos(a);
        var tipX = cx + r * 0.9 * sinA;
        var tipY = cy - r * 0.9 * cosA;
        var tailX = cx - r * 0.5 * sinA;
        var tailY = cy + r * 0.5 * cosA;
        var wing = r * 0.3;
        dc.setColor(accent, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([
            [tipX, tipY],
            [cx + wing * cosA, cy + wing * sinA],
            [tailX, tailY],
            [cx - wing * cosA, cy - wing * sinA]
        ]);
        dc.setPenWidth(1);

        // Distance in the watch's unit setting.
        var statute = System.getDeviceSettings().distanceUnits == System.UNIT_STATUTE;
        var shown = statute ? bestDist * 0.621371d : bestDist;
        var unit = WatchUi.loadResource(statute ? Rez.Strings.DistanceUnitMi : Rez.Strings.DistanceUnitKm) as String;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 0.74, Graphics.FONT_MEDIUM, shown.format("%.2f") + " " + unit, Graphics.TEXT_JUSTIFY_CENTER);

        drawHint(dc, cx, h);
    }

    private function drawHint(dc as Dc, cx as Number, h as Number) as Void {
        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 0.88, Graphics.FONT_XTINY, WatchUi.loadResource(Rez.Strings.SwitchHint) as String,
            Graphics.TEXT_JUSTIFY_CENTER);
    }
}
