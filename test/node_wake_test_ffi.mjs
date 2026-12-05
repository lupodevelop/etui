export function after(ms, f) {
  setTimeout(f, ms);
}

export function nowMs() {
  return Date.now();
}

export function resize(cols, rows) {
  const before = [process.stdout.columns, process.stdout.rows];
  process.stdout.columns = cols;
  process.stdout.rows = rows;
  process.stdout.emit("resize");
  [process.stdout.columns, process.stdout.rows] = before;
}
