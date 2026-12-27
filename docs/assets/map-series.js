// The original GIF uses full-sized, transparent updates with "keep" disposal.
// A few complete, lossless reference frames bound the work needed on a seek.
(() => {
  const references = new Set([0, 9, 26, 52, 78, 104, 130, 133, 156, 182, 208, 209, 211]);
  const end = 212;  // The next eight printed week labels repeat 2022-W01 to W08.
  function split(bytes) {
    const data = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
    const header = bytes.slice(0, 13);
    if (data.getUint16(6, true) !== 1280 || data.getUint16(8, true) !== 720 || bytes[10] & 128) {
      throw new Error('The weekly animation has changed format.');
    }
    const frames = [];
    let cursor = 13, start = 0;
    while (cursor < bytes.length && frames.length < end) {
      const type = bytes[cursor];
      if (type === 0x21) {
        if (bytes[cursor + 1] === 0xf9) start = cursor;
        cursor += 2;
      } else if (type === 0x2c) {
        if (bytes[cursor + 9] !== 0x87 || bytes[start + 3] !== 5 ||
            data.getUint16(cursor + 5, true) !== 1280 || data.getUint16(cursor + 7, true) !== 720) {
          throw new Error('Unexpected weekly frame format.');
        }
        cursor += 10 + 768 + 1;
      } else {
        throw new Error('Missing weekly frame.');
      }
      while (cursor < bytes.length && bytes[cursor]) cursor += 1 + bytes[cursor];
      if (++cursor > bytes.length) throw new Error('Incomplete weekly frame.');
      if (type === 0x2c) {
        const n = frames.length;
        if (references.has(n)) {
          frames.push({key: true, url: n === 133 ? 'assets/week-2024-30.webp' : 'assets/weeks/' + n + '.webp'});
        } else {
          const gif = new Blob([header, bytes.subarray(start, cursor), new Uint8Array([59])], {type: 'image/gif'});
          frames.push({key: false, url: URL.createObjectURL(gif)});
        }
      }
    }
    if (frames.length !== end) throw new Error('Unexpected number of weeks.');
    return frames;
  }
  window.loadWeeklyMaps = async () => {
    const response = await fetch('images/animation.gif');
    if (!response.ok) throw new Error('Unable to load the weekly animation.');
    return split(new Uint8Array(await response.arrayBuffer()));
  };
})();
