export function after(ms, f) {
  setTimeout(f, ms);
}

export function burst(times, ms, f) {
  let left = times;
  const timer = setInterval(() => {
    f();
    if (--left === 0) clearInterval(timer);
  }, ms);
}
