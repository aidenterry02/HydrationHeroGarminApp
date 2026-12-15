import Toybox.Communications;
import Toybox.Lang;
import Toybox.System;

// Looks up real places near the user from OpenStreetMap (Overpass API).
// The request goes through the paired phone (Garmin Connect app must be connected).
class PlaceSearch {
    // Public Overpass servers, tried in order if one fails.
    const SERVERS = [
        "https://maps.mail.ru/osm/tools/overpass/api/interpreter",
        "https://overpass-api.de/api/interpreter",
        "https://overpass.kumi.systems/api/interpreter"
    ];
    const SMALL_RADIUS_M = 8000;
    const LARGE_RADIUS_M = 40000;
    const REFETCH_DISTANCE_KM = 1.0d;
    const RETRY_MS = 30000;

    enum {
        STATUS_IDLE,
        STATUS_SEARCHING,
        STATUS_DONE,
        STATUS_NO_PHONE,
        STATUS_ERROR
    }

    private var _water as Boolean;
    private var _status as Number = STATUS_IDLE;
    private var _places as Array<Array<Double> > = [] as Array<Array<Double> >;
    private var _fetchLat as Double?;
    private var _fetchLon as Double?;
    private var _radius as Number = SMALL_RADIUS_M;
    private var _onDone as Method;
    private var _failedAt as Number = 0;
    private var _server as Number = 0;
    private var _errorCode as Number = 0;

    function initialize(water as Boolean, onDone as Method) {
        _water = water;
        _onDone = onDone;
    }

    function getStatus() as Number {
        return _status;
    }

    // Last HTTP / Connect IQ error code, shown on screen to help debugging.
    function getErrorCode() as Number {
        return _errorCode;
    }

    function getPlaces() as Array<Array<Double> > {
        return _places;
    }

    // Starts a search if we haven't searched yet or the user has moved far enough.
    function update(lat as Double, lon as Double) as Void {
        if (_status == STATUS_SEARCHING) {
            return;
        }
        if (_status == STATUS_NO_PHONE || _status == STATUS_ERROR) {
            // Wait a bit before retrying a failed search.
            if (System.getTimer() - _failedAt < RETRY_MS) {
                return;
            }
        } else if (_fetchLat != null) {
            if (Utils.haversine(lat, lon, _fetchLat as Double, _fetchLon as Double) < REFETCH_DISTANCE_KM) {
                return;
            }
        }
        _fetchLat = lat;
        _fetchLon = lon;
        _radius = SMALL_RADIUS_M;
        _server = 0;
        request();
    }

    private function request() as Void {
        _status = STATUS_SEARCHING;
        var around = "(around:" + _radius + "," + (_fetchLat as Double).format("%.5f") + "," + (_fetchLon as Double).format("%.5f") + ")";
        var query;
        if (_water) {
            query = "[out:json][timeout:20];(node[\"amenity\"=\"drinking_water\"]" + around
                + ";node[\"amenity\"=\"water_point\"]" + around
                + ";node[\"drinking_water\"=\"yes\"]" + around + ";);out 25;";
        } else {
            query = "[out:json][timeout:20];(nwr[\"shop\"=\"alcohol\"]" + around
                + ";nwr[\"shop\"=\"wine\"]" + around
                + ";nwr[\"shop\"=\"beverages\"]" + around + ";);out center 25;";
        }
        Communications.makeWebRequest(
            SERVERS[_server],
            { "data" => query },
            {
                :method => Communications.HTTP_REQUEST_METHOD_POST,
                :headers => {
                    "Content-Type" => Communications.REQUEST_CONTENT_TYPE_URL_ENCODED,
                    "Accept" => "application/json",
                    "User-Agent" => "HydrationHero/1.0 (Garmin Connect IQ watch app)"
                },
                :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
            },
            method(:onResponse)
        );
    }

    function onResponse(code as Number, data as Dictionary or String or Null) as Void {
        if (code == Communications.BLE_CONNECTION_UNAVAILABLE) {
            _status = STATUS_NO_PHONE;
            _failedAt = System.getTimer();
            _onDone.invoke();
            return;
        }
        // A 200 without "elements" is an error page (e.g. a ban notice), not "nothing found".
        if (code != 200 || !(data instanceof Dictionary) || !((data as Dictionary)["elements"] instanceof Array)) {
            _errorCode = code == 200 ? -1 : code;
            // Try the next server before giving up.
            if (_server < SERVERS.size() - 1) {
                _server++;
                request();
                return;
            }
            _status = STATUS_ERROR;
            _failedAt = System.getTimer();
            _onDone.invoke();
            return;
        }

        var places = [] as Array<Array<Double> >;
        var elements = (data as Dictionary)["elements"];
        if (elements instanceof Array) {
            for (var i = 0; i < elements.size(); i++) {
                var el = elements[i];
                if (!(el instanceof Dictionary)) {
                    continue;
                }
                var src = el;
                if (el["lat"] == null && el["center"] instanceof Dictionary) {
                    src = el["center"] as Dictionary;
                }
                var lat = src["lat"];
                var lon = src["lon"];
                if (lat != null && lon != null) {
                    places.add([(lat as Numeric).toDouble(), (lon as Numeric).toDouble()]);
                }
            }
        }

        // Nothing close by: widen the search once.
        if (places.size() == 0 && _radius < LARGE_RADIUS_M) {
            _radius = LARGE_RADIUS_M;
            request();
            return;
        }

        _places = places;
        _status = STATUS_DONE;
        _onDone.invoke();
    }
}
