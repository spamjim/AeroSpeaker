// Restores the AERO speaker's preset buttons. For the Android app "HTTP Shortcuts":
// create a Scripting Shortcut and paste this whole file in as its code.
// Edit the stations here to change them. The first one listed is the one that survives a power-off.
const SPEAKER = '192.168.1.38';
const STATIONS = [
  { slot: 1, name: 'WVXU', url: 'http://stream.cinradio.org/wvxu' },
  { slot: 2, name: 'WGUC', url: 'http://stream.cinradio.org/wguc' },
  { slot: 3, name: 'Mix 107.7', url: 'http://stream.revma.ihrhls.com/zc1781' },
  { slot: 4, name: 'WGTZ 92.9', url: 'http://live.amperwave.net/direct/alphacorporate-wgtzfmaac-ibc4' },
  { slot: 5, name: 'MPIR Comedy', url: 'http://s3.voscast.com:8454/stream.mp3' },
  { slot: 6, name: 'Lux Radio Theatre', url: 'http://streaming.live365.com/a07058' }
];

const SERVICE = 'urn:schemas-wiimu-com:service:PlayQueue:1';

function esc(s) {
  return String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
}
function unesc(s) {
  return s.replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&quot;/g, '"').replace(/&apos;/g, "'").replace(/&amp;/g, '&');
}

function call(command, argName, argValue) {
  const arg = argName ? '<' + argName + '>' + esc(argValue) + '</' + argName + '>' : '';
  const result = sendHttpRequest('http://' + SPEAKER + ':49152/upnp/control/PlayQueue1', {
    method: 'POST',
    headers: { 'Content-Type': 'text/xml; charset="utf-8"', 'SOAPACTION': '"' + SERVICE + '#' + command + '"' },
    body: '<?xml version="1.0" encoding="utf-8"?>' +
      '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">' +
      '<s:Body><u:' + command + ' xmlns:u="' + SERVICE + '">' + arg + '</u:' + command + '></s:Body></s:Envelope>'
  });
  if (result.status === 'networkError') {
    throw new Error('Cannot reach the speaker. Is it on, and is this phone on the home Wi-Fi?');
  }
  return { ok: result.status === 'success', body: (result.response && result.response.body) || '' };
}

function must(command, argName, argValue) {
  const r = call(command, argName, argValue);
  if (!r.ok) { throw new Error('The speaker refused ' + command + '.'); }
  return r.body;
}

// Slot number -> stored playlist name (still XML-escaped once, as the speaker keeps it).
function readMap() {
  const xml = unesc(must('GetKeyMapping'));
  const map = {};
  const re = /<Key(\d+)>\s*<Name>([^<]*)<\/Name>/g;
  let m;
  while ((m = re.exec(xml)) !== null) { map[m[1]] = unesc(m[2]); }
  return map;
}

function playlist(queue, name, url) {
  const didl = '<?xml version="1.0"?><DIDL-Lite xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:upnp="urn:schemas-upnp-org:metadata-1-0/upnp/" xmlns:song="www.wiimu.com/song/" xmlns="urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/">' +
    '<upnp:class>object.item.audioItem.musicTrack</upnp:class><item><song:bitrate>0</song:bitrate><song:id>0</song:id><dc:title>' + esc(name) + '</dc:title><upnp:artist>' + esc(name) + '</upnp:artist><upnp:album></upnp:album>' +
    '<res protocolInfo="http-get:*:audio/mpeg:DLNA.ORG_PN=MP3;DLNA.ORG_OP=01;" duration="0">' + esc(url) + '</res><upnp:albumArtURI></upnp:albumArtURI></item></DIDL-Lite>';
  return '<?xml version="1.0"?><PlayList><ListName>' + esc(queue) + '</ListName><ListInfo><Radio>1</Radio><SourceName>CustomRadio</SourceName><PicUrl></PicUrl><TrackNumber>1</TrackNumber><SearchUrl></SearchUrl><Quality>0</Quality></ListInfo>' +
    '<Tracks><Track1><URL>' + esc(url) + '</URL><Metadata>' + esc(didl) + '</Metadata><Id>0</Id><Key></Key><Source>CustomRadio</Source></Track1></Tracks></PlayList>';
}

function countReady() {
  const map = readMap();
  return STATIONS.filter(function (s) {
    if (!map[s.slot] || map[s.slot].split('_#~')[0] !== s.name) { return false; }
    const r = call('BrowseQueue', 'QueueName', map[s.slot]);
    return r.ok && unesc(r.body).indexOf('<URL>' + esc(s.url) + '</URL>') >= 0;
  }).length;
}

function restore() {
  if (countReady() === STATIONS.length) { return 'All presets are already working.'; }

  const old = readMap();
  Object.keys(old).forEach(function (k) { call('DeleteQueue', 'QueueName', old[k]); });

  const stamp = new Date().toISOString().slice(0, 19).replace('T', ' ');
  const names = {};
  STATIONS.forEach(function (s, i) {
    names[s.slot] = s.name + '_#~' + stamp;
    // Only a CreateQueue playlist survives a power-off, and the speaker can hold just one of those.
    must(i === 0 ? 'CreateQueue' : 'AppendQueue', 'QueueContext', playlist(names[s.slot], s.name, s.url));
  });

  let keys = '<Key0></Key0>';
  for (let k = 1; k <= 6; k++) {
    keys += '<Key' + k + '>' + (names[k] ? '<Name>' + esc(names[k]) + '</Name><Source>CustomRadio</Source><PicUrl></PicUrl>' : '') + '</Key' + k + '>';
  }
  must('SetKeyMapping', 'QueueContext', '<?xml version="1.0"?><KeyList><ListName>KeyMappingQueue</ListName><MaxNumber>7</MaxNumber>' + keys + '</KeyList>');

  // Deleting any playlist appears to make the speaker write its playlists to permanent storage.
  must('AppendQueue', 'QueueContext', playlist('Dummy', 'Dummy', STATIONS[0].url));
  call('DeleteQueue', 'QueueName', 'Dummy');

  const ready = countReady();
  if (ready !== STATIONS.length) { throw new Error('Only ' + ready + ' of ' + STATIONS.length + ' presets are ready.'); }
  return 'Restored ' + ready + ' presets.';
}

let message;
try { message = restore(); } catch (e) { message = 'Restore failed: ' + e.message; }
showToast(message);
