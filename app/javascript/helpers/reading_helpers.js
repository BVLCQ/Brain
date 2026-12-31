// No key says yes to what was not on the screen long enough to be read (keyboard.md §1): a second, more than a double press takes, and little
// for who reads.
const READING = 1000

// Calls back when what is drawn now has been in sight for that second, which counts from the paint: a page behind another is not painted.
// Returns what gives the wait up.
export function onceRead(read) {
  let reading
  const painting = requestAnimationFrame(() => { reading = setTimeout(read, READING) })

  return () => {
    cancelAnimationFrame(painting)
    clearTimeout(reading)
  }
}

// Every key's press ends as a click of the button, which only the mouse and the finger count (`detail`).
export function pressedByKey(event) {
  return event.detail === 0
}
