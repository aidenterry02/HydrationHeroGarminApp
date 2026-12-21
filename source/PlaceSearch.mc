import Toybox.Communications;
import Toybox.Lang;
import Toybox.System;

// Looks up real places near the user with the Geoapify Places API (OpenStreetMap data).
// The request goes through the paired phone (Garmin Connect app must be connected).
// The API key lives in source/ApiKey.mc, which is not committed (see ApiKey.mc.example).
class PlaceSearch {
    const PLACES_URL = "https://api.geoapify.com/v2/places";
    const WATER_CATEGORIES = "amenity.drinking_water,emergency.drinking_water,waterway.water_point";
    // Places that sell water, used when no public fountains are mapped nearby.
    const WATER_STORE_CATEGORIES = "commercial.convenience,commercial.supermarket,service.vehicle.fuel";
    const LIQUOR_CATEGORIES = "commercial.food_and_drink.drinks";
    const SMALL_RADIUS_M = 8000;
    const LARGE_RADIUS_M = 40000;
    const MAX_RESULTS = 10;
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
    private var _names as Array<String> = [] as Array<String>;
    private var _startedAt as Number = 0;
    private var _fetchLat as Double?;
    private var _fetchLon as Double?;
    private var _radius as Number = SMALL_RADIUS_M;
    private var _includeStores as Boolean = false;   // water mode: also look for stores
    private var _onDone as Method;
    private var _failedAt as Number = 0;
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

    // Name of each place in getPlaces(), same order.
    function getNames() as Array<String> {
        return _names;
    }

    // Forgets the last search spot so the next update() searches again.
    function reset() as Void {
        _fetchLat = null;
        _fetchLon = null;
        _places = [] as Array<Array<Double> >;
        _names = [] as Array<String>;
        if (_status != STATUS_SEARCHING) {
            _status = STATUS_IDLE;
        }
    }

    // Starts a search if we haven't searched yet or the user has moved far enough.
    function update(lat as Double, lon as Double) as Void {
        // A request that never came back (e.g. phone dropped) shouldn't block searching forever.
        if (_status == STATUS_SEARCHING && System.getTimer() - _startedAt < RETRY_MS) {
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
        _includeStores = false;
        request();
    }

    private function categories() as String {
        if (!_water) {
            return LIQUOR_CATEGORIES;
        }
        return _includeStores ? WATER_CATEGORIES + "," + WATER_STORE_CATEGORIES : WATER_CATEGORIES;
    }

    private function request() as Void {
        _status = STATUS_SEARCHING;
        _startedAt = System.getTimer();
        var lat = (_fetchLat as Double).format("%.5f");
        var lon = (_fetchLon as Double).format("%.5f");
        Communications.makeWebRequest(
            PLACES_URL,
            {
                "categories" => categories(),
                "filter" => "circle:" + lon + "," + lat + "," + _radius,
                "bias" => "proximity:" + lon + "," + lat,
                "limit" => MAX_RESULTS,
                "apiKey" => ApiKey.GEOAPIFY
            },
            {
                :method => Communications.HTTP_REQUEST_METHOD_GET,
                :headers => { "Accept" => "application/json" },
                :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
            },
            method(:onResponse)
        );
    }

    function onResponse(code as Number, data as Dictionary or String or Null) as Void {
        if (_fetchLat == null) {
            // reset() was called mid-search: this answer is for the old position, so drop it.
            _status = STATUS_IDLE;
            return;
        }
        if (code == Communications.BLE_CONNECTION_UNAVAILABLE) {
            _status = STATUS_NO_PHONE;
            _failedAt = System.getTimer();
            _onDone.invoke();
            return;
        }
        if (code != 200 || !(data instanceof Dictionary) || !((data as Dictionary)["features"] instanceof Array)) {
            _errorCode = code == 200 ? -1 : code;
            _status = STATUS_ERROR;
            _failedAt = System.getTimer();
            _onDone.invoke();
            return;
        }

        var places = [] as Array<Array<Double> >;
        var names = [] as Array<String>;
        var features = (data as Dictionary)["features"] as Array;
        for (var i = 0; i < features.size(); i++) {
            var f = features[i];
            if (!(f instanceof Dictionary) || !(f["properties"] instanceof Dictionary)) {
                continue;
            }
            var props = f["properties"] as Dictionary;
            var lat = props["lat"];
            var lon = props["lon"];
            if (lat != null && lon != null) {
                places.add([(lat as Numeric).toDouble(), (lon as Numeric).toDouble()]);
                var name = props["name"];
                names.add(name instanceof String ? name as String : "");
            }
        }

        // Nothing close by: for water, first add stores that sell water, then widen the radius.
        if (places.size() == 0) {
            if (_water && !_includeStores) {
                _includeStores = true;
                request();
                return;
            }
            if (_radius < LARGE_RADIUS_M) {
                _radius = LARGE_RADIUS_M;
                request();
                return;
            }
        }

        _places = places;
        _names = names;
        _status = STATUS_DONE;
        _onDone.invoke();
    }
}
