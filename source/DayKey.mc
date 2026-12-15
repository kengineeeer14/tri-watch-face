import Toybox.Lang;
import Toybox.Time;
import Toybox.Time.Gregorian;

// YYYYMMDD of the day `daysAgo` days before today; midday avoids day-boundary and DST rounding
function dayKey(daysAgo as Number) as Number {
    var moment = new Time.Moment(Time.today().value() - daysAgo * Gregorian.SECONDS_PER_DAY + Gregorian.SECONDS_PER_DAY / 2);
    var info = Gregorian.info(moment, Time.FORMAT_SHORT);
    return (info.year as Number) * 10000 + (info.month as Number) * 100 + (info.day as Number);
}
