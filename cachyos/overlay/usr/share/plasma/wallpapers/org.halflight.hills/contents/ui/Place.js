// Where things go on the lock and sign-in screens. The clock and the controls are drawn by
// different programs at sign-in, so both take their places from here.
.pragma library

function clock(width, height) { return Math.max(1, Math.min(height * 0.52, width * 0.292)); }
// The left edge everything lines up with. An average time is about 2.5 digit heights wide, and
// the edge stays put as the time gets wider or narrower.
function left(width, height) { return Math.round((width - 2.5 * clock(width, height)) / 2); }
