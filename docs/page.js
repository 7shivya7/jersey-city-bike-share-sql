// Draws the map page from DATA, which sql/11_map_data.sql writes to data.js.

// ---- small helpers ----

const $ = (id) => document.getElementById(id);
const signed = (value) => (value > 0 ? '+' : '') + value;
const hourName = (hour) => (hour % 12 || 12) + (hour < 12 ? ' AM' : ' PM');
const shortName = (station) =>
  station
    .replace('South Waterfront Walkway - ', '')
    .replace('Hoboken Terminal - Hudson St & Hudson Pl', 'Hoboken Terminal');

function element(tag, className, ...children) {
  const node = document.createElement(tag);
  if (className) node.className = className;
  node.append(...children);
  return node;
}

function bar(widthPct, color) {
  const node = element('i');
  node.style.width = widthPct + '%';
  if (color) node.style.background = color;
  return node;
}

function showTip(text, event) {
  const tip = $('tip');
  tip.textContent = text;
  tip.style.opacity = 1;
  tip.style.left = Math.max(8, Math.min(event.clientX + 14, innerWidth - tip.offsetWidth - 8)) + 'px';
  tip.style.top = Math.max(8, event.clientY - tip.offsetHeight - 12) + 'px';
}
const hideTip = () => ($('tip').style.opacity = 0);

// Anything with a data-tip attribute inside root shows it on hover.
function addTips(root) {
  root.onpointermove = (event) => {
    const target = event.target.closest('[data-tip]');
    if (target) showTip(target.dataset.tip, event);
    else hideTip();
  };
  root.onpointerleave = hideTip;
}

// Horizontal grid lines with a number on the left, for the two line charts.
const gridLines = (values, y, left, right) =>
  values
    .map((value) => `
      <line x1="${left}" x2="${right}" y1="${y(value)}" y2="${y(value)}" stroke="var(--line)"/>
      <text x="${left - 8}" y="${y(value) + 5}" text-anchor="end" font-size="13" fill="var(--mute)">${value}</text>`)
    .join('');

// ---- map ----

const stations = DATA.stations.map(([name, city, lat, lng, profiles]) => ({ name, city, lat, lng, profiles }));
let weekend = false;
let mapScale = 1;

// Average day for a station: [bikes in or out, [level after each hour]].
// Stations that were closed in the chosen season don't have one.
const profile = (station) => station.profiles[$('season').value + (weekend ? 0 : 1)];
const level = (station) => profile(station)?.[1][+$('hour').value] ?? 0;
const radius = (station) => Math.sqrt(Math.abs(level(station))) * 5 * mapScale;

// Turns latitude and longitude into pixels. A degree of longitude is shorter
// than a degree of latitude here, so it's scaled down first.
function projection(width, height) {
  const squeeze = Math.cos((40.73 * Math.PI) / 180);
  const xs = stations.map((s) => s.lng * squeeze);
  const ys = stations.map((s) => s.lat);
  const west = Math.min(...xs), east = Math.max(...xs);
  const south = Math.min(...ys), north = Math.max(...ys);
  const padding = Math.min(56, width * 0.1);
  const scale = Math.min((width - 2 * padding) / (east - west), (height - 2 * padding) / (north - south));
  const left = (width - scale * (east - west)) / 2;
  const top = (height - scale * (north - south)) / 2;
  return {
    x: (lng) => left + (lng * squeeze - west) * scale,
    y: (lat) => top + (north - lat) * scale,
  };
}

function drawMap() {
  const svg = $('map');
  const width = svg.clientWidth;
  const height = svg.clientHeight;
  const { x, y } = projection(width, height);
  mapScale = Math.min(width, height) / 640;

  const busiest = DATA.routes[0][4];
  const routes = DATA.routes.map(([latA, lngA, latB, lngB, trips]) => `
    <line x1="${x(lngA)}" y1="${y(latA)}" x2="${x(lngB)}" y2="${y(latB)}" stroke="#fff" stroke-linecap="round"
      stroke-opacity="${0.05 + (0.3 * trips) / busiest}" stroke-width="${1 + (5 * trips) / busiest}"/>`);

  // Each station is a small white dot, a circle for its bikes, and a larger
  // invisible circle that makes it easier to hover.
  const dots = stations.map((station, i) => {
    station.x = x(station.lng);
    station.y = y(station.lat);
    const center = `cx="${station.x}" cy="${station.y}"`;
    return `
      <g data-station="${i}">
        <circle ${center} r="2" fill="#fff" fill-opacity=".55"/>
        <circle ${center} r="0" fill-opacity=".82" class="bikes"/>
        <circle ${center} r="12" fill="transparent"/>
      </g>`;
  });

  const cityName = (name, lat, lng) => `<text x="${x(lng)}" y="${y(lat)}" fill="#fff" fill-opacity=".6"
    font-size="${width < 600 ? 15 : 20}" font-weight="600">${name}</text>`;

  svg.innerHTML =
    routes.join('') + dots.join('') +
    cityName('Hoboken', 40.7525, -74.051) + cityName('Jersey City', 40.7005, -74.066) +
    '<g id="labels"></g>';
  stations.forEach((station, i) => (station.group = svg.querySelector(`[data-station="${i}"]`)));
  updateMap();
}

// Everything that changes with the hour, the season or the kind of day.
function updateMap() {
  const hour = +$('hour').value;
  const clock = hour === 23 ? 'Midnight' : hourName(hour + 1); // levels are at the end of the hour
  $('clock').textContent = clock;
  $('hour').setAttribute('aria-valuetext', clock);

  for (const station of stations) {
    const circle = station.group.querySelector('.bikes');
    station.group.style.display = profile(station) ? '' : 'none';
    circle.setAttribute('r', Math.abs(level(station)) < 0.5 ? 0 : radius(station));
    circle.setAttribute('fill', level(station) > 0 ? '#d3f07f' : '#ff7d68');
  }

  const open = stations.filter(profile).sort((a, b) => level(b) - level(a));
  const list = (title, rows) =>
    element('div', '', element('b', '', title),
      ...rows.map((s) =>
        element('span', '', element('i', '', shortName(s.name)), element('span', '', signed(Math.round(level(s)))))));
  $('top').replaceChildren(list('Gained most', open.slice(0, 3)), list('Lost most', open.slice(-3).reverse()));

  drawLabels(open);
}

// Names the stations with the largest change, skipping any that would overlap.
function drawLabels(open) {
  const mapWidth = $('map').clientWidth;
  const largest = [...open].sort((a, b) => Math.abs(level(b)) - Math.abs(level(a))).slice(0, 9);
  const placed = [];
  let drawing = '';

  for (const station of largest) {
    if (Math.abs(level(station)) < 4) break;
    const name = shortName(station.name);
    const width = name.length * 7.4 + 8; // close enough without measuring the text
    const gap = radius(station) + 6;
    const fitsRight = station.x + gap + width < mapWidth;
    const left = fitsRight ? station.x + gap : station.x - gap - width;

    const overlaps = placed.some(
      (other) => left < other.left + other.width && left + width > other.left && Math.abs(station.y - other.y) < 18);
    if (overlaps || left < 4) continue;

    placed.push({ left, width, y: station.y });
    drawing += `<text x="${fitsRight ? left : left + width}" y="${station.y + 5}"
      text-anchor="${fitsRight ? 'start' : 'end'}" fill="#fff" stroke="#00463c" stroke-width="4" paint-order="stroke"
      font-size="14" font-weight="600">${name.replace('&', '&amp;')}</text>`;
  }
  $('labels').innerHTML = drawing;
}

$('map').onpointermove = (event) => {
  const group = event.target.closest('[data-station]');
  if (!group) return hideTip();
  const station = stations[group.dataset.station];
  const bikes = level(station);
  showTip(
    `${station.name}, ${station.city}\n` +
      `${bikes >= 0 ? 'Gained' : 'Lost'} ${Math.abs(bikes).toFixed(1)} bikes since midnight\n` +
      `${profile(station)[0]} bikes in or out a day`,
    event);
};
$('map').onpointerleave = hideTip;

// ---- map controls ----

let timer = null;

function pause() {
  clearInterval(timer);
  timer = null;
  $('play').textContent = 'Play';
}

function play() {
  $('play').textContent = 'Pause';
  timer = setInterval(() => {
    $('hour').value = (+$('hour').value + 1) % 24;
    updateMap();
  }, 800);
}

function setWeekend(value) {
  weekend = value;
  $('wd').setAttribute('aria-pressed', !weekend);
  $('we').setAttribute('aria-pressed', weekend);
  updateMap();
}

$('play').onclick = () => (timer ? pause() : play());
$('hour').oninput = () => {
  pause();
  updateMap();
};
$('season').onchange = updateMap;
$('wd').onclick = () => setWeekend(false);
$('we').onclick = () => setWeekend(true);

// ---- stations that need space, and stations that need a refill ----

function drawBalance() {
  const largestSwing = DATA.swing[0][1];
  $('swing').tBodies[0].append(
    ...DATA.swing.map(([station, swing, leftAtMidnight]) =>
      element('tr', '',
        element('td', '', shortName(station)),
        element('td', '', bar((swing / largestSwing) * 70), swing),
        element('td', '', signed(leftAtMidnight)))),
  );

  const largestLoss = DATA.drift[0][1];
  $('drift').append(
    ...DATA.drift.map(([station, perDay]) =>
      element('div', '',
        element('span', '', shortName(station)),
        element('span', '', bar((perDay / largestLoss) * 70), element('b', '', perDay)))),
  );
}

// ---- morning gain at Grove St PATH, one dot per weekday ----

function drawGrove() {
  const svg = $('grove');
  const width = svg.clientWidth;
  const firstDay = Date.parse('2025-12-01');
  const x = (day) => 38 + ((Date.parse(day) - firstDay) / 864e5 / 364) * (width - 50); // 864e5 ms in a day
  const y = (bikes) => 282 - ((bikes + 10) / 130) * 268;

  const months = { Dec: '2025-12-15', Mar: '2026-03-15', Jun: '2026-06-15', Sep: '2026-09-15', Nov: '2026-11-15' };
  const axis = Object.entries(months).map(([name, day]) =>
    `<text x="${x(day)}" y="310" text-anchor="middle" font-size="13" fill="var(--mute)">${name}</text>`);

  const dots = DATA.grove.map(([day, gain]) => {
    const date = new Date(day + 'T12:00').toLocaleDateString('en-US', { weekday: 'long', month: 'long', day: 'numeric' });
    const center = `cx="${x(day)}" cy="${y(gain)}"`;
    const inFall = day >= '2026-09';
    return `
      <g data-tip="${signed(gain)} bikes\n${date}">
        <circle ${center} r="11" fill="transparent"/>
        <circle ${center} r="4.5" fill="var(--fill)" fill-opacity="${inFall ? 1 : 0.42}"/>
      </g>`;
  });
  svg.innerHTML = gridLines([0, 50, 100], y, 38, width) + axis.join('') + dots.join('');
}

// ---- calendar of trips per day ----

function drawCalendar() {
  const svg = $('cal');
  const width = svg.clientWidth;
  const left = 34;
  const weeksPerRow = width < 700 ? 27 : 53; // two rows on a phone
  const rows = Math.ceil(53 / weeksPerRow);
  const cell = (width - left) / weeksPerRow;
  const rowHeight = 7 * cell + 34;
  const busiest = Math.max(...DATA.days);
  const dateOf = (i) => new Date(2025, 11, 1 + i); // December 1, 2025 was a Monday
  let drawing = '';

  for (let row = 0; row < rows; row++) {
    for (const [name, weekday] of [['Mon', 0], ['Fri', 4], ['Sun', 6]]) {
      drawing += `<text x="0" y="${row * rowHeight + 22 + (weekday + 0.72) * cell}" font-size="13"
        fill="var(--mute)">${name}</text>`;
    }
  }

  DATA.days.forEach((trips, i) => {
    const date = dateOf(i);
    const week = Math.floor(i / 7);
    const rowTop = Math.floor(week / weeksPerRow) * rowHeight;
    const x = left + (week % weeksPerRow) * cell;
    if (date.getDate() === 1 && x < width - 28) {
      const month = date.toLocaleDateString('en-US', { month: 'short' });
      drawing += `<text x="${x}" y="${rowTop + 13}" font-size="13" fill="var(--mute)">${month}</text>`;
    }
    const strength = Math.round(6 + (94 * trips) / busiest);
    const color = trips ? `color-mix(in srgb, var(--fill) ${strength}%, var(--bg))` : 'var(--coral)';
    const fullDate = date.toLocaleDateString('en-US', { weekday: 'long', month: 'long', day: 'numeric', year: 'numeric' });
    drawing += `<rect x="${x}" y="${rowTop + 22 + (i % 7) * cell}" width="${cell - 2}" height="${cell - 2}" rx="2"
      fill="${color}" data-tip="${trips.toLocaleString()} trips\n${fullDate}"/>`;
  });

  svg.style.height = rows * rowHeight + 'px';
  svg.innerHTML = drawing;
}

// ---- trips per hour on a weekday ----

function drawHours() {
  const svg = $('hours');
  const width = svg.clientWidth;
  const slot = (width - 124) / 23;
  const x = (hour) => 34 + hour * slot;
  const y = (trips) => 270 - (trips / 260) * 255;
  const hours = DATA.hours
    .filter(([isWeekday]) => isWeekday)
    .map(([, hour, members, casual]) => ({ hour, members, casual }));

  const axis = [0, 6, 12, 18].map((hour) => `<text x="${x(hour)}" y="292" text-anchor="${hour ? 'middle' : 'start'}"
    font-size="13" fill="var(--mute)">${hourName(hour)}</text>`);
  const line = (key, color) => `<path d="M${hours.map((h) => x(h.hour) + ' ' + y(h[key])).join('L')}" fill="none"
    stroke="${color}" stroke-width="2.5" stroke-linejoin="round"/>`;
  const label = (text, xPos, yPos, anchor) => `<text x="${xPos}" y="${yPos}" text-anchor="${anchor}" font-size="14"
    font-weight="600" fill="var(--ink)" stroke="var(--bg)" stroke-width="4" paint-order="stroke">${text}</text>`;
  const hoverAreas = hours.map((h) => `<rect x="${x(h.hour) - slot / 2}" y="0" width="${slot}" height="272"
    fill="transparent" data-tip="${hourName(h.hour)}\n${h.members} member trips\n${h.casual} casual trips"/>`);

  svg.innerHTML =
    gridLines([0, 100, 200], y, 34, x(23)) + axis.join('') +
    line('members', 'var(--fill)') + line('casual', 'var(--coral)') +
    label('Members', x(18) + 12, y(hours[18].members) + 2, 'start') +
    label('Casual riders', x(12), y(hours[12].casual) - 12, 'middle') +
    hoverAreas.join('');
}

// ---- electric against classic bikes ----

function drawElectric() {
  const longest = Math.max(...DATA.electric.map(([, classic]) => classic));
  const rows = DATA.electric.map(([distance, classic, electric, savedPct]) => {
    const row = element('div', '',
      element('span', '', distance),
      element('span', '',
        bar((classic / longest) * 100, 'var(--coral)'), bar((electric / longest) * 100, 'var(--fill)')),
      element('b', '', `-${savedPct}%`));
    row.dataset.tip = `${classic} minutes on a classic bike\n${electric} minutes on an electric bike`;
    return row;
  });
  $('save').append(...rows);
}

// ---- start ----

drawBalance();
drawElectric();
['grove', 'cal', 'hours', 'save'].forEach((id) => addTips($(id)));

// These depend on the width of the page, so they're drawn again when it changes.
function drawCharts() {
  drawMap();
  drawGrove();
  drawCalendar();
  drawHours();
}
drawCharts();
new ResizeObserver(drawCharts).observe(document.body);
