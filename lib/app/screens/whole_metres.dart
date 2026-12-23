/// The depth to show: only metres fully reached. The small allowance keeps a
/// rounding error from showing 110 m as 109.
int wholeMetres(double depth) => (depth + 1e-6).floor();
