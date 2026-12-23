/// The simulation's fixed rate, whatever the frame rate is.
const stepsPerSecond = 60;

/// The nearest whole number of steps in [seconds].
int stepsIn(double seconds) => (seconds * stepsPerSecond).round();
