import Toybox.Application;
import Toybox.Lang;

// Manually entered calorie intake per day.
//
// A watch face has no text input, so meals are typed in the app settings (Garmin Connect app) as
// four numeric fields. Whenever a field differs from the last values seen, the sum of all fields is
// stored as today's intake, so values left over from yesterday do not count until something is edited.
// A day that repeats exactly the same values as the previous entry is therefore not detected
// (change any field, e.g. 600 -> 601, to record it).
class CalorieIntake {

    private const KEY_LOG = "intakeLog";
    private const KEY_SNAPSHOT = "intakeFields";
    private const MEAL_KEYS = ["MealBreakfast", "MealLunch", "MealDinner", "MealSnack"];
    private const KEEP_DAYS = 14;

    // Reads the settings and records today's intake if any meal field was edited
    function sync() as Void {
        var fields = [] as Array<Number>;
        var total = 0;
        for (var i = 0; i < MEAL_KEYS.size(); i++) {
            var value = Application.Properties.getValue(MEAL_KEYS[i]);
            var kcal = value instanceof Number && value > 0 ? value : 0;
            fields.add(kcal);
            total += kcal;
        }

        var snapshot = Application.Storage.getValue(KEY_SNAPSHOT);
        if (snapshot instanceof Array && snapshot.size() == fields.size()) {
            var changed = false;
            for (var i = 0; i < fields.size(); i++) {
                if ((snapshot[i] as Number) != fields[i]) {
                    changed = true;
                }
            }
            if (!changed) {
                return;
            }
        }

        var log = readLog();
        log[dayKey(0)] = total;
        // Drop old days so the stored log stays small
        var oldest = dayKey(KEEP_DAYS - 1);
        var keys = log.keys();
        for (var i = 0; i < keys.size(); i++) {
            if (keys[i] < oldest) {
                log.remove(keys[i]);
            }
        }
        Application.Storage.setValue(KEY_LOG, log as Dictionary<Application.Storage.KeyType, Application.Storage.ValueType>);
        Application.Storage.setValue(KEY_SNAPSHOT, fields as Array<Application.Storage.ValueType>);
    }

    // Intake of the last `days` days, oldest to newest and ending with today.
    // Past days with nothing entered are null; today counts as 0 so the IN value and the balance ring
    // stay visible after midnight, before the first meal of the new day is entered.
    function getHistory(days as Number) as Array<Number or Null> {
        var log = readLog();
        var result = [] as Array<Number or Null>;
        for (var i = days - 1; i >= 0; i--) {
            var value = log[dayKey(i)];
            if (value instanceof Number) {
                result.add(value);
            } else {
                result.add(i == 0 ? 0 : null);
            }
        }
        return result;
    }

    private function readLog() as Dictionary<Number, Number> {
        var stored = Application.Storage.getValue(KEY_LOG);
        return (stored instanceof Dictionary ? stored : {}) as Dictionary<Number, Number>;
    }
}
