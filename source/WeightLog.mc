import Toybox.Application;
import Toybox.Lang;
import Toybox.UserProfile;

// Daily body weight in grams, taken from the user profile (kept up to date by Garmin Connect / a scale).
// The watch only knows the current weight, so the history is built by storing one value per day.
class WeightLog {

    private const KEY_LOG = "weightLog";
    private const KEEP_DAYS = 14;

    // Stores today's profile weight; does nothing when it is unavailable or unchanged
    function sync() as Void {
        var weight = UserProfile.getProfile().weight;
        if (weight == null || weight <= 0) {
            return;
        }
        var grams = weight.toNumber();
        var log = readLog();
        var today = dayKey(0);
        if (log[today] == grams) {
            return;
        }
        log[today] = grams;
        var oldest = dayKey(KEEP_DAYS - 1);
        var keys = log.keys();
        for (var i = 0; i < keys.size(); i++) {
            if (keys[i] < oldest) {
                log.remove(keys[i]);
            }
        }
        Application.Storage.setValue(KEY_LOG, log as Dictionary<Application.Storage.KeyType, Application.Storage.ValueType>);
    }

    // Weight of the last `days` days, oldest to newest and ending with today (null = not recorded)
    function getHistory(days as Number) as Array<Number or Null> {
        var log = readLog();
        var result = [] as Array<Number or Null>;
        for (var i = days - 1; i >= 0; i--) {
            var value = log[dayKey(i)];
            result.add(value instanceof Number ? value : null);
        }
        return result;
    }

    private function readLog() as Dictionary<Number, Number> {
        var stored = Application.Storage.getValue(KEY_LOG);
        return (stored instanceof Dictionary ? stored : {}) as Dictionary<Number, Number>;
    }
}
