export function after(ms, f) {
  setTimeout(f, ms);
}

export function nowMs() {
  return Date.now();
}
