import Toybox.Lang;
import Toybox.Math;

module Utils {
    const EARTH_RADIUS_KM = 6371.0d;

    // Wraps any angle into [0, 360). Monkey C's % only works on integers.
    function normalizeDegrees(deg as Numeric) as Double {
        var d = deg.toDouble();
        while (d < 0) {
            d += 360.0d;
        }
        while (d >= 360.0d) {
            d -= 360.0d;
        }
        return d;
    }

    // Great-circle distance in kilometres.
    function haversine(lat1 as Double, lon1 as Double, lat2 as Double, lon2 as Double) as Double {
        var dLat = Math.toRadians(lat2 - lat1);
        var dLon = Math.toRadians(lon2 - lon1);
        var sLat = Math.sin(dLat / 2);
        var sLon = Math.sin(dLon / 2);
        var a = sLat * sLat + Math.cos(Math.toRadians(lat1)) * Math.cos(Math.toRadians(lat2)) * sLon * sLon;
        return EARTH_RADIUS_KM * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
    }

    // Initial compass bearing from point 1 to point 2, in degrees from true north.
    function bearing(lat1 as Double, lon1 as Double, lat2 as Double, lon2 as Double) as Double {
        var phi1 = Math.toRadians(lat1);
        var phi2 = Math.toRadians(lat2);
        var dLon = Math.toRadians(lon2 - lon1);
        var y = Math.sin(dLon) * Math.cos(phi2);
        var x = Math.cos(phi1) * Math.sin(phi2) - Math.sin(phi1) * Math.cos(phi2) * Math.cos(dLon);
        return normalizeDegrees(Math.toDegrees(Math.atan2(y, x)));
    }
}
