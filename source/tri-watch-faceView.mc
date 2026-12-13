import Toybox.Activity;
import Toybox.ActivityMonitor;
import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.UserProfile;
import Toybox.WatchUi;

class tri_watch_faceView extends WatchUi.WatchFace {

    function initialize() {
        WatchFace.initialize();
    }

    // Sporty palette: pure black background (saves AMOLED power) with a fluorescent green accent
    private const COLOR_NEON = 0x39FF14;
    private const COLOR_TEXT = 0xFFFFFF;
    private const COLOR_MUTED = 0x9AA39A;
    private const COLOR_DIVIDER = 0x1F6B12;
    private const COLOR_GRID = 0x2E3A2E;
    private const COLOR_TRACK = 0x2A2A2A;
    private const COLOR_STEPS = 0x2D9BFF;
    private const COLOR_CALORIES = 0xFF7A00;
    private const COLOR_GOLD = 0xFFD600;
    private const COLOR_WARN = 0xFFC400;
    private const COLOR_ALERT = 0xFF3030;

    // Font sizes in pixels (used when vector fonts are available)
    private const DATE_FONT_SIZE = 36;
    private const TIME_FONT_SIZE = 100;
    private const GRAPH_FONT_SIZE = 20;
    private const DISTANCE_FONT_SIZE = 24;

    // Vertical positions of the top section (ratios of the screen height)
    private const BATTERY_Y_RATIO = 0.105;
    private const DATE_Y_RATIO = 0.2;
    private const TIME_Y_RATIO = 0.32;

    // Divider lines between sections (ratios of the screen size)
    private const DIVIDER_Y_RATIOS = [0.425, 0.668];
    private const DIVIDER_X_RATIO = 0.15;

    // Monthly distance summary: rows and columns (ratios of the screen size)
    private const DISTANCE_TITLE_Y_RATIO = 0.46;
    private const DISTANCE_LABEL_Y_RATIO = 0.53;
    private const DISTANCE_VALUE_Y_RATIO = 0.59;
    private const DISTANCE_BAR_Y_RATIO = 0.64;
    private const DISTANCE_BAR_W = 84;
    private const DISTANCE_BAR_H = 6;
    private const DISTANCE_COLUMNS_X_RATIO = [0.21, 0.5, 0.79];

    // Battery gauge geometry in pixels
    private const BATTERY_BODY_W = 40;
    private const BATTERY_BODY_H = 20;
    private const BATTERY_NUB_W = 3;
    private const BATTERY_GAP = 8;

    // Weekly graph layout (ratios of the screen size) and colors
    private const GRAPH_DAYS = 7;
    private const GRAPH_X_RATIO = 0.22;
    private const GRAPH_TITLE_Y_RATIO = 0.705;
    private const GRAPH_Y_RATIO = 0.75;
    private const GRAPH_W_RATIO = 0.56;
    private const GRAPH_H_RATIO = 0.105;
    private const AXIS_LABEL_GAP = 4;
    private const GOAL_DASH_W = 4;
    private const STEPS_COLOR = COLOR_STEPS;
    private const CALORIES_COLOR = COLOR_CALORIES;

    private var _isSleeping as Boolean = false;
    private var _stepsHistory as Array<Number or Null> = [] as Array<Number or Null>;
    private var _caloriesHistory as Array<Number or Null> = [] as Array<Number or Null>;
    private var _historyMinute as Number = -1;
    private var _runMeters as Float = 0.0;
    private var _bikeMeters as Float = 0.0;
    private var _swimMeters as Float = 0.0;
    private var _distanceFont as FontType = Graphics.FONT_TINY;
    private var _dateFont as FontType = Graphics.FONT_MEDIUM;
    private var _graphFont as FontType = Graphics.FONT_XTINY;
    private var _timeFont as FontType = Graphics.FONT_NUMBER_HOT;

    function onLayout(dc as Dc) as Void {
        // Vector fonts need API 4.0+; otherwise keep the built-in fonts
        if (Graphics has :getVectorFont) {
            var faces = ["RobotoCondensedBold", "RobotoRegular"];
            var dateFont = Graphics.getVectorFont({:face => faces, :size => DATE_FONT_SIZE});
            var timeFont = Graphics.getVectorFont({:face => faces, :size => TIME_FONT_SIZE});
            var graphFont = Graphics.getVectorFont({:face => faces, :size => GRAPH_FONT_SIZE});
            var distanceFont = Graphics.getVectorFont({:face => faces, :size => DISTANCE_FONT_SIZE});
            if (dateFont != null && timeFont != null && graphFont != null && distanceFont != null) {
                _distanceFont = distanceFont;
                _graphFont = graphFont;
                _dateFont = dateFont;
                _timeFont = timeFont;
            }
        }
    }

    function onShow() as Void {
    }

    // Update the view
    function onUpdate(dc as Dc) as Void {
        var width = dc.getWidth();
        var height = dc.getHeight();
        var center_x = width / 2;

        var clockTime = System.getClockTime();
        var info = Time.Gregorian.info(Time.now(), Time.FORMAT_SHORT);
        var days = ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"];
        var dayName = days[(info.day_of_week as Number) - 1];

        var dateString = Lang.format("$1$/$2$/$3$ $4$", [
            info.year,
            (info.month as Number).format("%02d"),
            (info.day as Number).format("%02d"),
            dayName
        ]);
        // Hour:minute:second (seconds are dropped in low-power mode, where they cannot be updated every second)
        var timeString = _isSleeping
            ? Lang.format("$1$:$2$", [clockTime.hour.format("%02d"), clockTime.min.format("%02d")])
            : Lang.format("$1$:$2$:$3$", [clockTime.hour.format("%02d"), clockTime.min.format("%02d"), clockTime.sec.format("%02d")]);

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();

        // Battery icon + level, centered as a group
        var stats = System.getSystemStats();
        drawBattery(dc, center_x, height * BATTERY_Y_RATIO, stats.battery, stats.charging);

        // Date (year / month / day / weekday)
        dc.setColor(COLOR_TEXT, Graphics.COLOR_TRANSPARENT);
        dc.drawText(center_x, height * DATE_Y_RATIO, _dateFont, dateString, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        dc.setColor(COLOR_NEON, Graphics.COLOR_TRANSPARENT);
        dc.drawText(center_x, height * TIME_Y_RATIO, _timeFont, timeString, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        // Weekly history graph and monthly distances are refreshed once a minute
        if (clockTime.min != _historyMinute) {
            _historyMinute = clockTime.min;
            updateHistory();
            updateMonthlyDistances();
        }

        // Divider lines between the time, monthly and weekly sections
        dc.setColor(COLOR_DIVIDER, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        for (var i = 0; i < DIVIDER_Y_RATIOS.size(); i++) {
            var dividerY = (height * DIVIDER_Y_RATIOS[i]).toNumber();
            dc.drawLine((width * DIVIDER_X_RATIO).toNumber(), dividerY, (width * (1.0 - DIVIDER_X_RATIO)).toNumber(), dividerY);
        }

        // Monthly distance per sport, titled with the current month (e.g. "DEC TOTAL")
        var months = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"];
        dc.setColor(COLOR_NEON, Graphics.COLOR_TRANSPARENT);
        dc.drawText(center_x, height * DISTANCE_TITLE_Y_RATIO, _graphFont, months[(info.month as Number) - 1] + " TOTAL", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        var labels = ["RUN (km)", "BIKE (km)", "SWIM (km)"];
        var meters = [_runMeters, _bikeMeters, _swimMeters];
        var goalKeys = ["RunGoalKm", "BikeGoalKm", "SwimGoalKm"];
        for (var i = 0; i < labels.size(); i++) {
            var columnX = width * DISTANCE_COLUMNS_X_RATIO[i];
            var goal = getGoal(goalKeys[i]);
            var valueText = formatDistance(meters[i]) + (goal > 0 ? "/" + goal : "");
            dc.setColor(COLOR_MUTED, Graphics.COLOR_TRANSPARENT);
            dc.drawText(columnX, height * DISTANCE_LABEL_Y_RATIO, _graphFont, labels[i], Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            dc.setColor(COLOR_TEXT, Graphics.COLOR_TRANSPARENT);
            dc.drawText(columnX, height * DISTANCE_VALUE_Y_RATIO, _distanceFont, valueText, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            if (goal > 0) {
                drawProgressBar(dc, columnX, height * DISTANCE_BAR_Y_RATIO, meters[i] / (goal * 1000.0));
            }
        }
        var graphX = (width * GRAPH_X_RATIO).toNumber();
        var graphY = (height * GRAPH_Y_RATIO).toNumber();
        var graphW = (width * GRAPH_W_RATIO).toNumber();
        var graphH = (height * GRAPH_H_RATIO).toNumber();
        dc.setColor(COLOR_GRID, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        dc.drawLine(graphX, graphY + graphH, graphX + graphW, graphY + graphH);
        dc.drawLine(graphX, graphY + graphH / 2, graphX + graphW, graphY + graphH / 2);
        dc.drawLine(graphX, graphY, graphX + graphW, graphY);
        // Axis max includes the daily goal so the goal line always stays inside the graph
        var stepsGoal = getGoal("StepsGoal");
        var caloriesGoal = getGoal("CalorieGoal");
        var stepsMax = getMaxValue(_stepsHistory, stepsGoal);
        var caloriesMax = getMaxValue(_caloriesHistory, caloriesGoal);
        drawAxisLabels(dc, graphX, graphY, graphW, graphH, stepsMax, caloriesMax);
        drawGoalLine(dc, stepsGoal, stepsMax, graphX, graphY, graphW, graphH, STEPS_COLOR);
        drawGoalLine(dc, caloriesGoal, caloriesMax, graphX, graphY, graphW, graphH, CALORIES_COLOR);
        drawLineGraph(dc, _stepsHistory, stepsMax, graphX, graphY, graphW, graphH, STEPS_COLOR);
        drawLineGraph(dc, _caloriesHistory, caloriesMax, graphX, graphY, graphW, graphH, CALORIES_COLOR);

        // Title (like the monthly one) and legend; both series cover the last GRAPH_DAYS days, dashed lines are the daily goals
        dc.setColor(COLOR_NEON, Graphics.COLOR_TRANSPARENT);
        dc.drawText(center_x, height * GRAPH_TITLE_Y_RATIO, _graphFont, "WEEKLY", Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        var legendY = graphY + graphH + GRAPH_FONT_SIZE;
        dc.setColor(STEPS_COLOR, Graphics.COLOR_TRANSPARENT);
        dc.drawText(center_x - 10, legendY, _graphFont, "STEPS", Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(CALORIES_COLOR, Graphics.COLOR_TRANSPARENT);
        dc.drawText(center_x + 10, legendY, _graphFont, "CAL", Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Sums the distance of runs, rides and swims started since the beginning of the current month (local time)
    private function updateMonthlyDistances() as Void {
        var run = 0.0;
        var bike = 0.0;
        var swim = 0.0;
        var dayOfMonth = Time.Gregorian.info(Time.now(), Time.FORMAT_SHORT).day as Number;
        var since = Time.today().value() - (dayOfMonth - 1) * 86400;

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
        _runMeters = run;
        _bikeMeters = bike;
        _swimMeters = swim;
    }

    // Meters -> km as "12.3" ("123" from 100 km up, to keep the text short)
    private function formatDistance(meters as Float) as String {
        var km = meters / 1000.0;
        return km.format(km >= 100 ? "%.0f" : "%.1f");
    }

    // Monthly goal in km from the app settings (0 = no goal)
    private function getGoal(key as String) as Number {
        var goal = Application.Properties.getValue(key);
        return goal instanceof Number ? goal : 0;
    }

    // Progress bar centered on (centerX, centerY); turns green once the goal is reached
    private function drawProgressBar(dc as Dc, centerX as Numeric, centerY as Numeric, ratio as Float) as Void {
        var left = (centerX - DISTANCE_BAR_W / 2).toNumber();
        var top = (centerY - DISTANCE_BAR_H / 2).toNumber();
        dc.setColor(COLOR_TRACK, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(left, top, DISTANCE_BAR_W, DISTANCE_BAR_H);

        var clamped = ratio > 1.0 ? 1.0 : ratio;
        var fillW = (DISTANCE_BAR_W * clamped).toNumber();
        if (fillW > 0) {
            dc.setColor(ratio >= 1.0 ? COLOR_GOLD : COLOR_NEON, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(left, top, fillW, DISTANCE_BAR_H);
        }
    }

    // Builds the last GRAPH_DAYS days (oldest to newest) ending with today's live values
    private function updateHistory() as Void {
        var steps = [] as Array<Number or Null>;
        var calories = [] as Array<Number or Null>;
        var todayStart = Time.today().value();
        var history = ActivityMonitor.getHistory();
        if (history != null) {
            for (var i = history.size() - 1; i >= 0; i--) {
                var day = history[i];
                var startOfDay = day.startOfDay;
                // Today is appended below from getInfo(), so skip it if the history already contains it
                if (startOfDay != null && startOfDay.value() >= todayStart) {
                    continue;
                }
                steps.add(day.steps);
                calories.add(day.calories);
            }
        }

        var today = ActivityMonitor.getInfo();
        steps.add(today.steps);
        calories.add(today.calories);

        if (steps.size() > GRAPH_DAYS) {
            steps = steps.slice(steps.size() - GRAPH_DAYS, null);
            calories = calories.slice(calories.size() - GRAPH_DAYS, null);
        }
        _stepsHistory = steps;
        _caloriesHistory = calories;
    }

    // Steps scale on the left and calories scale on the right, at the top and middle gridlines
    private function drawAxisLabels(dc as Dc, x as Number, y as Number, w as Number, h as Number, stepsMax as Number, caloriesMax as Number) as Void {
        var midY = y + h / 2;

        dc.setColor(STEPS_COLOR, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x - AXIS_LABEL_GAP, y, _graphFont, formatAxisValue(stepsMax), Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.drawText(x - AXIS_LABEL_GAP, midY, _graphFont, formatAxisValue(stepsMax / 2), Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);

        dc.setColor(CALORIES_COLOR, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x + w + AXIS_LABEL_GAP, y, _graphFont, formatAxisValue(caloriesMax), Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.drawText(x + w + AXIS_LABEL_GAP, midY, _graphFont, formatAxisValue(caloriesMax / 2), Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Largest of the values and the goal, at least 1 so an all-zero series still maps onto the baseline
    private function getMaxValue(values as Array<Number or Null>, goal as Number) as Number {
        var maxValue = goal > 1 ? goal : 1;
        for (var i = 0; i < values.size(); i++) {
            var v = values[i];
            if (v != null && v > maxValue) {
                maxValue = v;
            }
        }
        return maxValue;
    }

    // 12345 -> "12.3k", 800 -> "800"
    private function formatAxisValue(value as Number) as String {
        if (value >= 1000) {
            return (value / 1000.0).format("%.1f") + "k";
        }
        return value.format("%d");
    }

    // Dashed horizontal line at the daily goal (skipped when no goal is set)
    private function drawGoalLine(dc as Dc, goal as Number, maxValue as Number, x as Number, y as Number, w as Number, h as Number, color as Number) as Void {
        if (goal <= 0) {
            return;
        }
        var goalY = y + h - (h * goal.toFloat() / maxValue).toNumber();
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(1);
        for (var dx = 0; dx < w; dx += GOAL_DASH_W * 2) {
            var endX = dx + GOAL_DASH_W < w ? dx + GOAL_DASH_W : w;
            dc.drawLine(x + dx, goalY, x + endX, goalY);
        }
    }

    // Draws values (oldest first, right-aligned to GRAPH_DAYS slots) as a line scaled from 0 to maxValue
    private function drawLineGraph(dc as Dc, values as Array<Number or Null>, maxValue as Number, x as Number, y as Number, w as Number, h as Number, color as Number) as Void {
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        var firstSlot = GRAPH_DAYS - values.size();
        var prevX = null;
        var prevY = null;
        for (var i = 0; i < values.size(); i++) {
            var v = values[i];
            if (v == null) {
                prevX = null;
                prevY = null;
                continue;
            }
            var px = x + (w * (firstSlot + i) / (GRAPH_DAYS - 1)).toNumber();
            var py = y + h - (h * v.toFloat() / maxValue).toNumber();
            if (prevX != null && prevY != null) {
                dc.drawLine(prevX as Number, prevY as Number, px, py);
            }
            dc.fillCircle(px, py, 3);
            prevX = px;
            prevY = py;
        }
    }

    // Draws a battery gauge followed by the percentage, centered on (centerX, centerY)
    private function drawBattery(dc as Dc, centerX as Numeric, centerY as Numeric, battery as Float, charging as Boolean) as Void {
        var color = getBatteryColor(battery, charging);
        var text = battery.format("%d") + "%";
        var textW = dc.getTextWidthInPixels(text, _dateFont);
        var totalW = BATTERY_BODY_W + BATTERY_NUB_W + BATTERY_GAP + textW;

        var left = (centerX - totalW / 2).toNumber();
        var top = (centerY - BATTERY_BODY_H / 2).toNumber();

        // Outline and terminal nub
        dc.setColor(COLOR_TEXT, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawRoundedRectangle(left, top, BATTERY_BODY_W, BATTERY_BODY_H, 3);
        dc.fillRectangle(left + BATTERY_BODY_W, top + BATTERY_BODY_H / 4, BATTERY_NUB_W, BATTERY_BODY_H / 2);

        // Fill proportional to the remaining charge
        var innerW = BATTERY_BODY_W - 6;
        var fillW = (innerW * battery / 100.0).toNumber();
        if (fillW > 0) {
            dc.setColor(color, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(left + 3, top + 3, fillW, BATTERY_BODY_H - 6);
        }

        if (charging) {
            drawChargingBolt(dc, left + BATTERY_BODY_W / 2, top + BATTERY_BODY_H / 2);
        }

        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(left + BATTERY_BODY_W + BATTERY_NUB_W + BATTERY_GAP, centerY, _dateFont, text, Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function getBatteryColor(battery as Float, charging as Boolean) as Number {
        if (charging) {
            return COLOR_NEON;
        }
        if (battery <= 20) {
            return COLOR_ALERT;
        }
        if (battery <= 50) {
            return COLOR_WARN;
        }
        return COLOR_NEON;
    }

    // Lightning bolt drawn over the battery gauge while charging
    private function drawChargingBolt(dc as Dc, cx as Number, cy as Number) as Void {
        var points = [
            [cx + 2, cy - 8],
            [cx - 5, cy + 1],
            [cx - 1, cy + 1],
            [cx - 2, cy + 8],
            [cx + 5, cy - 1],
            [cx + 1, cy - 1]
        ];
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.fillPolygon(points);
    }

    // Called when this View is removed from the screen. Save the
    // state of this View here. This includes freeing resources from
    // memory.
    function onHide() as Void {
    }

    // The user has just looked at their watch. Timers and animations may be started here.
    function onExitSleep() as Void {
        _isSleeping = false;
        WatchUi.requestUpdate();
    }

    // Terminate any active timers and prepare for slow updates.
    function onEnterSleep() as Void {
        _isSleeping = true;
        WatchUi.requestUpdate();
    }

}
