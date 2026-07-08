window.addEventListener('message', function(event) {
    const data = event.data;

    if (data.action === "show") {
        const hud = document.getElementById('perf-hud');
        if (data.visible) {
            hud.style.display = 'flex';
        } else {
            hud.style.display = 'none';
        }
    } else if (data.action === "update") {
        // Update current speed
        document.getElementById('current-speed').textContent = data.speed;

        // Update top speed
        const topSpeedVal = document.getElementById('top-speed-value');
        if (data.topSpeed > 0) {
            topSpeedVal.textContent = data.topSpeed + " KM/H";
        } else {
            topSpeedVal.textContent = "--";
        }

        // Update timer
        const timeVal = document.getElementById('time-value');
        if (data.time > 0) {
            timeVal.textContent = data.time.toFixed(2) + "s";
        } else {
            timeVal.textContent = "--s";
        }

        // Update benchmark limits
        const benchTimeVal = document.getElementById('bench-time');
        if (data.benchTime !== undefined) {
            if (data.benchTime > 0) {
                benchTimeVal.textContent = data.benchTime.toFixed(2) + "s";
            } else if (data.benchTime === -1.0) {
                benchTimeVal.textContent = "N/A";
            } else {
                benchTimeVal.textContent = "--s";
            }
        }

        const benchSpeedVal = document.getElementById('bench-speed');
        if (data.benchSpeed !== undefined) {
            if (data.benchSpeed > 0) {
                benchSpeedVal.textContent = data.benchSpeed + " KM/H";
            } else {
                benchSpeedVal.textContent = "--";
            }
        }

        // Update status badge & tooltip text
        const badge = document.getElementById('status-badge');
        const tooltip = document.getElementById('tooltip-text');

        // Reset state classes
        badge.className = 'status-badge';

        if (data.state === "idle") {
            badge.textContent = "IDLE";
            badge.classList.add('state-idle');
            tooltip.textContent = "Stop vehicle completely to start test.";
        } else if (data.state === "ready") {
            badge.textContent = "READY";
            badge.classList.add('state-ready');
            tooltip.textContent = "READY: Accelerate to start the timer!";
        } else if (data.state === "measuring") {
            badge.textContent = "TESTING";
            badge.classList.add('state-measuring');
            tooltip.textContent = "TESTING: Accelerating to 100 km/h...";
        } else if (data.state === "done") {
            badge.textContent = "DONE";
            badge.classList.add('state-done');
            tooltip.textContent = "FINISHED! Stop vehicle to reset.";
        }
    }
});
