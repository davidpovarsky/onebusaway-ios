const assert = require('node:assert/strict');
const { createHash } = require('node:crypto');
const { readFileSync } = require('node:fs');
const path = require('node:path');

// These are the Git-tracked payloads used by MOT's DTO, mapper and adapter tests.
// sourceCommit identifies their last content change, independent of capture time.
const sourceCommit = '7ca6a888c97eceb478f15cbb90125e5bd690650f';
const fixturesDir = path.join(__dirname, '../Tests/Fixtures');
const fixtures = [
  {
    file: 'route_33285_fulldata.json',
    sha256: 'e7f062380673f50f4023a7a14574ad0410d2e8096aaad2ed0989d6ef85b47a6a'
  },
  {
    file: 'route_33285_stops.json',
    sha256: '8648a19d7fad998998639ae8fffdd8b5391f9e4f554eb7a1e9dcd948859dfdf3'
  }
];

function readFixture({ file, sha256 }) {
  const bytes = readFileSync(path.join(fixturesDir, file));
  const actual = createHash('sha256').update(bytes).digest('hex');
  assert.equal(actual, sha256, file + ' SHA-256 differs from the reviewed fixture');

  const payload = JSON.parse(bytes.toString('utf8'));
  assert.equal(payload.success, true, file + ' must be a successful MOT response');
  return payload.data;
}

function stopIdentities(stops) {
  return stops.map(({ stopSequence, stopid, stopcode }) => [stopSequence, stopid, stopcode]);
}

const [fullRoute, stopResponse] = fixtures.map(readFixture);
const routeID = 33285;
const routeName = '31';
const headsign = '\u05d2\u05d9\u05dc\u05d4';
const { route } = stopResponse;

assert.equal(fullRoute.routeId, routeID, 'Full-data route identity');
assert.equal(route.routeId, routeID, 'Stops response route identity');
assert.equal(fullRoute.routeName, routeName, 'Full-data route number');
assert.equal(route.routeName, routeName, 'Stops response route number');
assert.equal(fullRoute.headsign.he, headsign, 'Full-data Hebrew headsign');
assert.equal(route.tripHeadSign.he, headsign, 'Stops response Hebrew headsign');

const orderedStops = stopIdentities(fullRoute.stops);
assert.equal(orderedStops.length, 55, 'Reviewed stop count');
assert.deepEqual(stopIdentities(route.stops), orderedStops, 'Ordered stop sequence and identities');

console.log(JSON.stringify({ sourceCommit, routeID, routeName, headsign, stopCount: orderedStops.length, fixtures }));
