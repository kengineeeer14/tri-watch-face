import Toybox.Activity;
import Toybox.Application;
import Toybox.Complications;
import Toybox.Lang;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.UserProfile;

// Month-to-date Run / Bike / Swim distance in meters.
//
// Run and Bike come from the weekly distance complications, which also include Edge and Zwift
// activities synced to Garmin Connect. Only Run and Bike use this weekly mechanism: Swim has no
// weekly complication. A complication only knows the current week, so the increase
// since the previous reading is accumulated per month in Application.Storage.
// The activity history on the watch is used as a lower bound (and is the only source for Swim).
// Keep all data access in this class so the source can later be replaced (e.g. by Garmin Connect).
//
// Known limitations:
// - First install: the whole current week is counted as this month's distance if the week began
//   this month (weeks are assumed to start on Monday), so a week spanning two months may include
//   a little of last month's distance.
// - Late sync: an activity is counted in the month in which the watch first reads the updated weekly
//   value, not the month it was recorded. Recording on the last day of a month and syncing in the
//   next month counts it in the next month.
// - Week rollover: a complication only reports the current week. An activity recorded in the old week
//   but synced after the week rolled over (e.g. Sunday's ride synced on Monday) never shows up
//   and is lost.
// - Swim: there is no weekly swim complication, so Swim only covers activities recorded on the
//   watch itself (no Edge / Zwift).
class MonthlyDistance {

    private const KEY_MONTH = "distMonth";
    private const KEY_RUN = "run";
    private const KEY_BIKE = "bike";

    var runMeters as Float = 0.0;
    var bikeMeters as Float = 0.0;
    var swimMeters as Float = 0.0;

    function update() as Void {
        var info = Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        var day = info.day as Number;
        var monthKey = (info.year as Number) * 100 + (info.month as Number);
        var since = Time.today().value() - (day - 1) * 86400;

        // Weeks start on Monday here; used only to decide whether a week we first see began this month
        var daysSinceMonday = ((info.day_of_week as Number) + 5) % 7;
        var weekStartedThisMonth = day - daysSinceMonday >= 1;

        resetIfNewMonth(monthKey);

        var history = readHistory(since);
        var run = accumulate(KEY_RUN, Complications.COMPLICATION_TYPE_WEEKLY_RUN_DISTANCE, weekStartedThisMonth);
        var bike = accumulate(KEY_BIKE, Complications.COMPLICATION_TYPE_WEEKLY_BIKE_DISTANCE, weekStartedThisMonth);

        runMeters = run > history[0] ? run : history[0];
        bikeMeters = bike > history[1] ? bike : history[1];
        swimMeters = history[2];
    }

    // A new month restarts the totals but keeps the last weekly reading, so the part of the
    // current week that happened last month is not counted
    private function resetIfNewMonth(monthKey as Number) as Void {
        var stored = Application.Storage.getValue(KEY_MONTH);
        if (stored == monthKey) {
            return;
        }
        Application.Storage.setValue(KEY_RUN + "Acc", 0.0);
        Application.Storage.setValue(KEY_BIKE + "Acc", 0.0);
        if (stored == null) {
            Application.Storage.deleteValue(KEY_RUN + "Last");
            Application.Storage.deleteValue(KEY_BIKE + "Last");
        }
        Application.Storage.setValue(KEY_MONTH, monthKey);
    }

    // Adds the increase of the weekly value since the last reading; a lower value means a new week started
    private function accumulate(prefix as String, type as Complications.Type, weekStartedThisMonth as Boolean) as Float {
        var accStored = Application.Storage.getValue(prefix + "Acc");
        var acc = accStored instanceof Float ? accStored : 0.0;
        var current = readWeeklyDistance(type);
        if (current == null) {
            return acc;
        }

        var lastStored = Application.Storage.getValue(prefix + "Last");
        var last = current;
        if (lastStored instanceof Float) {
            last = lastStored;
        } else if (weekStartedThisMonth) {
            // First reading ever: the whole current week belongs to this month
            last = 0.0;
        }
        acc += current >= last ? current - last : current;

        Application.Storage.setValue(prefix + "Acc", acc);
        Application.Storage.setValue(prefix + "Last", current);
        return acc;
    }

    // Weekly distance in meters from the system complication, or null when unavailable
    private function readWeeklyDistance(type as Complications.Type) as Float? {
        try {
            var value = Complications.getComplication(new Complications.Id(type)).value;
            if (value instanceof Number || value instanceof Float || value instanceof Long || value instanceof Double) {
                return value.toFloat();
            }
        } catch (e) {
        }
        return null;
    }

    // [run, bike, swim] meters of activities started since `since` (epoch seconds) in the watch's own history
    private function readHistory(since as Number) as Array<Float> {
        var run = 0.0;
        var bike = 0.0;
        var swim = 0.0;
        var iterator = UserProfile.getUserActivityHistory();
        var activity = iterator.next();
        while (activity != null) {
            var start = activity.startTime;
            var distance = activity.distance;
            if (start != null && distance != null && start.value() >= since) {
                if (activity.type == Activity.SPORT_RUNNING) {
                    run += distance;
                } else if (activity.type == Activity.SPORT_CYCLING) {
                    bike += distance;
                } else if (activity.type == Activity.SPORT_SWIMMING) {
                    swim += distance;
                }
            }
            activity = iterator.next();
        }
        return [run, bike, swim] as Array<Float>;
    }
}
