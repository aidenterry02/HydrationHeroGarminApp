import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.Sensor;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

class MainView extends WatchUi.View {
    private var _lat as Double?;
    private var _lon as Double?;
    private var _freshFix as Boolean = false;   // false while only the last known position is available
    private var _heading as Float = 0.0;        // latest compass reading, degrees from north
    private var _shownHeading as Float = 0.0;   // smoothed value actually drawn
    private var _timer as Timer.Timer?;
    private var _waterMode as Boolean = true;
    private var _waterSearch as PlaceSearch;
    private var _liquorSearch as PlaceSearch;

    // Saved spots further away than this are ignored.
    const MAX_SAVED_KM = 40.0d;
    // Compass animation: redraw every 100 ms, closing 25% of the gap each frame.
    const TICK_MS = 100;
    const SMOOTHING = 0.25;

    function onShow() as Void {
        // Start from the last known position so the screen isn't stuck on "Getting GPS..."
        // while the watch gets a fresh fix.
        if (_lat == null) {
            setPosition(Position.getInfo());
        }
        var t = new Timer.Timer();
        t.start(method(:onTick), TICK_MS, true);
        _timer = t;
    }

    function onHide() as Void {
        if (_timer != null) {
            (_timer as Timer.Timer).stop();
            _timer = null;
        }
    }

    // Polls the compass and eases the drawn heading toward it, taking the short way round.
    function onTick() as Void {
        var info = Sensor.getInfo();
        if (info has :heading && info.heading != null) {
            _heading = Math.toDegrees(info.heading as Float).toFloat();
        }
        var delta = _heading - _shownHeading;
        while (delta > 180) {
            delta -= 360;
        }
        while (delta < -180) {
            delta += 360;
        }
        if (delta > 0.3 || delta < -0.3) {
            _shownHeading = Utils.normalizeDegrees(_shownHeading + delta * SMOOTHING).toFloat();
            WatchUi.requestUpdate();
        }
    }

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
        var fresh = info.accuracy != Position.QUALITY_LAST_KNOWN;
        if (!fresh && _freshFix) {
            return;   // never fall back from a live fix to an old position
        }
        if (fresh && !_freshFix) {
            // First live fix: the last known position may have been far away, so search again here.
            _waterSearch.reset();
            _liquorSearch.reset();
        }
        _freshFix = fresh;
        var deg = (info.position as Position.Location).toDegrees();
        _lat = deg[0].toDouble();
        _lon = deg[1].toDouble();
        currentSearch().update(_lat as Double, _lon as Double);
        // Fall back to GPS course over ground while moving, only when there is no compass reading.
        if (Sensor.getInfo().heading == null && info.heading != null && info.speed != null && info.speed > 0.5) {
            _heading = Math.toDegrees(info.heading).toFloat();
        }
        WatchUi.requestUpdate();
    }

    function setSensor(info as Sensor.Info) as Void {
        if (info.heading != null) {
            _heading = Math.toDegrees(info.heading).toFloat();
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
        var bestName = "";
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
                    if (l == 0) {
                        var names = search.getNames();
                        bestName = i < names.size() ? names[i] : "";
                    } else {
                        bestName = WatchUi.loadResource(Rez.Strings.SavedSpot) as String;
                    }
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
            drawGpsStatus(dc, cx, h);
            drawHint(dc, cx, h);
            return;
        }
        var target = best as Array<Double>;
        var dir = Utils.bearing(lat, lon, target[0], target[1]);

        // Compass dial that rotates with the watch, so N always points north.
        var cy = h * 0.5;
        var r = w * 0.22;
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawCircle(cx, cy, r);
        for (var deg = 0; deg < 360; deg += 30) {
            var t = Math.toRadians(deg - _shownHeading);
            var inner = (deg % 90 == 0) ? r * 0.82 : r * 0.9;
            dc.drawLine(cx + inner * Math.sin(t), cy - inner * Math.cos(t), cx + r * Math.sin(t), cy - r * Math.cos(t));
        }
        dc.setPenWidth(1);
        var labels = ["N", "E", "S", "W"];
        for (var k = 0; k < 4; k++) {
            var lt = Math.toRadians(k * 90 - _shownHeading);
            var lr = r * 0.66;
            dc.setColor(k == 0 ? Graphics.COLOR_RED : Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx + lr * Math.sin(lt), cy - lr * Math.cos(lt), Graphics.FONT_XTINY, labels[k],
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }

        // Arrow pointing at the target.
        var a = Math.toRadians(Utils.normalizeDegrees(dir - _shownHeading));
        var sinA = Math.sin(a);
        var cosA = Math.cos(a);
        var tipX = cx + r * 0.78 * sinA;
        var tipY = cy - r * 0.78 * cosA;
        var tailX = cx - r * 0.35 * sinA;
        var tailY = cy + r * 0.35 * cosA;
        var wing = r * 0.22;
        dc.setColor(accent, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([
            [tipX, tipY],
            [cx + wing * cosA, cy + wing * sinA],
            [tailX, tailY],
            [cx - wing * cosA, cy - wing * sinA]
        ]);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(cx, cy, 3);

        // Distance in the watch's unit setting.
        var statute = System.getDeviceSettings().distanceUnits == System.UNIT_STATUTE;
        var shown = statute ? bestDist * 0.621371d : bestDist;
        var unit = WatchUi.loadResource(statute ? Rez.Strings.DistanceUnitMi : Rez.Strings.DistanceUnitKm) as String;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 0.72, Graphics.FONT_MEDIUM, shown.format("%.2f") + " " + unit, Graphics.TEXT_JUSTIFY_CENTER);
        if (!bestName.equals("")) {
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, h * 0.83, Graphics.FONT_XTINY, bestName, Graphics.TEXT_JUSTIFY_CENTER);
        }
        drawGpsStatus(dc, cx, h);
    }

    // Warns while the app is still working from the watch's last known position.
    private function drawGpsStatus(dc as Dc, cx as Number, h as Number) as Void {
        if (!_freshFix) {
            dc.setColor(Graphics.COLOR_YELLOW, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, h * 0.22, Graphics.FONT_XTINY, WatchUi.loadResource(Rez.Strings.LastKnown) as String,
                Graphics.TEXT_JUSTIFY_CENTER);
        }
    }

    private function drawHint(dc as Dc, cx as Number, h as Number) as Void {
        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 0.88, Graphics.FONT_XTINY, WatchUi.loadResource(Rez.Strings.SwitchHint) as String,
            Graphics.TEXT_JUSTIFY_CENTER);
    }
}
