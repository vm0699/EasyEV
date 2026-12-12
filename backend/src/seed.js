// EasyEV Phase 1 test data (Chennai + Tamil Nadu highway corridors). All names are fictional sample data.
const { rng, round } = require('./util');

const VERSION = 6;

const PROVIDERS = [
  { id: 'zapgrid', name: 'ZapGrid', color: '#16a34a', desc: 'City fast-charging network' },
  { id: 'amphub', name: 'AmpHub', color: '#2563eb', desc: 'Malls, offices and hotels' },
  { id: 'voltway', name: 'VoltWay', color: '#9333ea', desc: 'Highway DC corridors' },
  { id: 'greencharge', name: 'GreenCharge', color: '#059669', desc: '100% solar-backed stations' },
  { id: 'plugpoint', name: 'PlugPoint', color: '#ea580c', desc: 'Neighbourhood AC charging' },
];

// [name, area, lat, lng, primary amenity, kind]
const CITY = [
  ['Velachery Mall Charging Hub', 'Velachery', 12.9915, 80.2167, 'mall'],
  ['Pondy Bazaar Smart Parking', 'T. Nagar', 13.0418, 80.2341, 'mall'],
  ['Guindy Tech Park P1', 'Guindy', 13.0109, 80.2120, 'workplace'],
  ['Adyar Food Street', 'Adyar', 13.0012, 80.2565, 'restaurant'],
  ['Anna Nagar Tower Park Bay', 'Anna Nagar', 13.0868, 80.2101, 'park'],
  ['Nungambakkam Grand Hotel Bay', 'Nungambakkam', 13.0569, 80.2425, 'hotel'],
  ['Egmore Central Plaza', 'Egmore', 13.0732, 80.2609, 'cafe'],
  ['Mylapore Tank Street Parking', 'Mylapore', 13.0339, 80.2690, 'restaurant'],
  ['OMR Sholinganallur Tech Hub', 'Sholinganallur', 12.9010, 80.2279, 'workplace'],
  ['Perungudi IT Corridor', 'Perungudi', 12.9654, 80.2461, 'workplace'],
  ['Siruseri IT Park Gate 2', 'Siruseri', 12.8255, 80.2185, 'workplace'],
  ['Thiruvanmiyur Beach Road Cafe', 'Thiruvanmiyur', 12.9830, 80.2594, 'cafe'],
  ['Besant Nagar Beach Point', 'Besant Nagar', 13.0002, 80.2700, 'restaurant'],
  ['Porur Junction FastCharge', 'Porur', 13.0382, 80.1565, 'restaurant'],
  ['Vadapalani Forum Parking', 'Vadapalani', 13.0500, 80.2121, 'mall'],
  ['Koyambedu Market Hub', 'Koyambedu', 13.0694, 80.1948, 'cafe'],
  ['Tambaram Railway Plaza', 'Tambaram', 12.9249, 80.1000, 'cafe'],
  ['Chromepet GST Road Bay', 'Chromepet', 12.9516, 80.1462, 'restaurant'],
  ['Airport Multi-Level Parking', 'Meenambakkam', 12.9941, 80.1709, 'cafe'],
  ['Medavakkam Main Road Mall', 'Medavakkam', 12.9171, 80.1923, 'mall'],
  ['Ambattur Industrial Estate', 'Ambattur', 13.1143, 80.1548, 'workplace'],
  ['Perambur Station Road', 'Perambur', 13.1210, 80.2329, 'cafe'],
  ['Royapuram Harbour Road', 'Royapuram', 13.1137, 80.2954, 'restaurant'],
  ['Kilpauk Garden Bay', 'Kilpauk', 13.0827, 80.2420, 'park'],
  ['Alwarpet Cafe Lane', 'Alwarpet', 13.0336, 80.2540, 'cafe'],
  ['Anna Salai Business Centre', 'Anna Salai', 13.0604, 80.2496, 'workplace'],
  ['Kelambakkam OMR End', 'Kelambakkam', 12.7867, 80.2206, 'restaurant'],
  ['ECR Injambakkam Resort', 'Injambakkam', 12.9160, 80.2500, 'hotel'],
  ['Avadi Bypass Charging', 'Avadi', 13.1067, 80.0970, 'restaurant'],
  ['Pallikaranai Marsh View Park', 'Pallikaranai', 12.9380, 80.2130, 'park'],
];
const HIGHWAY = [
  ['Sriperumbudur NH48 Plaza', 'Sriperumbudur', 12.9675, 79.9419],
  ['Walajapet Highway Halt', 'Walajapet', 12.9253, 79.3667],
  ['Vellore Fort Road Charge', 'Vellore', 12.9165, 79.1325],
  ['Ambur Highway Food Point', 'Ambur', 12.7904, 78.7166],
  ['Krishnagiri NH48 Junction', 'Krishnagiri', 12.5266, 78.2150],
  ['Hosur Gateway Hub', 'Hosur', 12.7409, 77.8253],
  ['Bengaluru Silk Board Hub', 'Bengaluru', 12.9177, 77.6238],
  ['Mahabalipuram Shore Road', 'Mahabalipuram', 12.6208, 80.1945],
  ['Cheyyur ECR Stop', 'Cheyyur', 12.3500, 80.0000],
  ['Marakkanam ECR Halt', 'Marakkanam', 12.1920, 79.9420],
  ['Puducherry Beach Road', 'Puducherry', 11.9330, 79.8330],
  ['Tiruvallur Bypass', 'Tiruvallur', 13.1439, 79.9086],
  ['Puttur Highway Stop', 'Puttur', 13.4426, 79.5530],
  ['Tirupati Alipiri Road', 'Tirupati', 13.6288, 79.4192],
  ['Chengalpattu NH32 Bay', 'Chengalpattu', 12.6921, 79.9707],
  ['Melmaruvathur NH32 Stop', 'Melmaruvathur', 12.4300, 79.8300],
  ['Tindivanam Bypass Hub', 'Tindivanam', 12.2340, 79.6553],
  ['Villupuram Junction', 'Villupuram', 11.9401, 79.4861],
  ['Ulundurpet Food Court', 'Ulundurpet', 11.6880, 79.2930],
  ['Perambalur NH38 Halt', 'Perambalur', 11.2320, 78.8800],
  ['Trichy Chathiram Hub', 'Tiruchirappalli', 10.8050, 78.6856],
  ['Melur Highway Stop', 'Melur', 10.0300, 78.3400],
  ['Acharapakkam NH32 Hub', 'Acharapakkam', 12.4500, 79.7900],
  ['Thiruvennainallur Halt', 'Thiruvennainallur', 11.5050, 79.1650],
  ['Ariyalur Cement Road Stop', 'Ariyalur', 11.0000, 78.8300],
  ['Viralimalai Highway Halt', 'Viralimalai', 10.6200, 78.5800],
  ['Kottampatti Bypass Stop', 'Kottampatti', 10.2700, 78.3500],
  ['Palamaner NH75 Halt', 'Palamaner', 12.9900, 78.7500],
  ['Bangarpet Bypass Hub', 'Bangarpet', 12.9800, 78.1700],
  ['Madurai Mattuthavani Hub', 'Madurai', 9.9440, 78.1550],
];

// Approximate public specs, used as sample data only.
const VEHICLE_CATALOG = [
  { make: 'Tata', model: 'Nexon EV 45', batteryKwh: 46.08, connectors: ['CCS2', 'Type 2'], maxDcKw: 60, maxAcKw: 7.2, effKwhPer100: 14.5, v2l: true },
  { make: 'Tata', model: 'Punch EV LR', batteryKwh: 35, connectors: ['CCS2', 'Type 2'], maxDcKw: 50, maxAcKw: 7.2, effKwhPer100: 13.5, v2l: true },
  { make: 'Tata', model: 'Tiago EV LR', batteryKwh: 24, connectors: ['CCS2', 'Type 2'], maxDcKw: 25, maxAcKw: 7.2, effKwhPer100: 12.5, v2l: false },
  { make: 'Tata', model: 'Curvv EV 55', batteryKwh: 55, connectors: ['CCS2', 'Type 2'], maxDcKw: 70, maxAcKw: 7.2, effKwhPer100: 15, v2l: true },
  { make: 'Tata', model: 'Xpres-T (Fleet)', batteryKwh: 26, connectors: ['Bharat DC-001', 'Type 2'], maxDcKw: 15, maxAcKw: 3.3, effKwhPer100: 12.8, v2l: false },
  { make: 'MG', model: 'ZS EV', batteryKwh: 50.3, connectors: ['CCS2', 'Type 2'], maxDcKw: 76, maxAcKw: 7.4, effKwhPer100: 16, v2l: true },
  { make: 'MG', model: 'Windsor EV', batteryKwh: 38, connectors: ['CCS2', 'Type 2'], maxDcKw: 45, maxAcKw: 7.4, effKwhPer100: 14, v2l: true },
  { make: 'MG', model: 'Comet EV', batteryKwh: 17.3, connectors: ['Type 2'], maxDcKw: 0, maxAcKw: 3.3, effKwhPer100: 10.5, v2l: false },
  { make: 'Mahindra', model: 'XUV400 EL Pro', batteryKwh: 39.4, connectors: ['CCS2', 'Type 2'], maxDcKw: 50, maxAcKw: 7.2, effKwhPer100: 15.5, v2l: false },
  { make: 'Mahindra', model: 'BE 6', batteryKwh: 79, connectors: ['CCS2', 'Type 2'], maxDcKw: 175, maxAcKw: 11, effKwhPer100: 15.5, v2l: true },
  { make: 'Hyundai', model: 'Creta Electric LR', batteryKwh: 51.4, connectors: ['CCS2', 'Type 2'], maxDcKw: 100, maxAcKw: 11, effKwhPer100: 14.8, v2l: true },
  { make: 'Hyundai', model: 'Ioniq 5', batteryKwh: 72.6, connectors: ['CCS2', 'Type 2'], maxDcKw: 220, maxAcKw: 11, effKwhPer100: 16.5, v2l: true },
  { make: 'BYD', model: 'Atto 3', batteryKwh: 60.48, connectors: ['CCS2', 'Type 2'], maxDcKw: 80, maxAcKw: 7, effKwhPer100: 15.5, v2l: true },
  { make: 'BYD', model: 'Seal', batteryKwh: 82.56, connectors: ['CCS2', 'Type 2'], maxDcKw: 150, maxAcKw: 7, effKwhPer100: 15, v2l: true },
  { make: 'Kia', model: 'EV6', batteryKwh: 84, connectors: ['CCS2', 'Type 2'], maxDcKw: 240, maxAcKw: 11, effKwhPer100: 17, v2l: true },
  { make: 'Citroen', model: 'eC3', batteryKwh: 29.2, connectors: ['CCS2', 'Type 2'], maxDcKw: 30, maxAcKw: 3.3, effKwhPer100: 13, v2l: false },
];


// C2C battery swap: only removable, same-model packs (2-wheelers / 3-wheelers). Specs are approximate sample values.
const SWAP_MODELS = [
  { id: 'vida_v1', name: 'Hero Vida V1 Pro pack', vehicle: 'Hero Vida V1 Pro (2 removable packs)', packKwh: 1.97, weightKg: 12.5, kind: '2W' },
  { id: 'bounce_e1', name: 'Bounce Infinity E1 pack', vehicle: 'Bounce Infinity E1', packKwh: 1.9, weightKg: 11, kind: '2W' },
  { id: 'generic_48v30', name: '48 V 30 Ah Li-ion scooter pack', vehicle: 'Low-speed e-scooters (common 48 V pack)', packKwh: 1.44, weightKg: 9, kind: '2W' },
  { id: 'erick_51v100', name: '51.2 V 100 Ah e-rickshaw pack', vehicle: 'E-rickshaw / e-cart (removable Li-ion)', packKwh: 5.1, weightKg: 38, kind: '3W' },
];
const SWAP_PACKS = [
  ['Ravi M', 'vida_v1', 96, 94, 49, 'Guindy', 13.0098, 80.2125, 'Spare pack, kept charged at home'],
  ['Divya S', 'vida_v1', 88, 91, 39, 'Saidapet', 13.0213, 80.2231, ''],
  ['Kumaresan', 'bounce_e1', 100, 89, 49, 'Velachery', 12.9791, 80.2205, 'Near Phoenix mall gate 2'],
  ['Asha T', 'generic_48v30', 92, 86, 29, 'T. Nagar', 13.0418, 80.2341, ''],
  ['Selvam Auto Stand', 'erick_51v100', 95, 88, 99, 'Ekkattuthangal', 13.0170, 80.2050, 'E-rickshaw drivers welcome'],
  ['Naveen K', 'bounce_e1', 81, 93, 39, 'Adyar', 13.0012, 80.2565, ''],
  ['Pooja R', 'vida_v1', 100, 97, 59, 'Nungambakkam', 13.0569, 80.2425, 'Evenings only'],
  ['Murugan E', 'erick_51v100', 90, 84, 89, 'Tambaram', 12.9249, 80.1000, ''],
].map(([ownerName, model, chargePct, sohPct, fee, area, lat, lng, notes], i) => ({ id: 'sp_' + (i + 1), ownerId: 'sim_swap_' + (i + 1), ownerName, model, chargePct, sohPct, fee, area, lat, lng, notes, available: true, rating: 4.4 + (i % 5) / 10, swaps: 3 + i * 2, sim: true, createdAt: new Date(Date.now() - (i + 2) * 86400e3).toISOString() }));

const PLACES = [
  { name: 'Chennai Central', lat: 13.0827, lng: 80.2757, region: 'Chennai' },
  { name: 'T. Nagar', lat: 13.0418, lng: 80.2341, region: 'Chennai' },
  { name: 'Velachery', lat: 12.9791, lng: 80.2209, region: 'Chennai' },
  { name: 'Anna Nagar', lat: 13.0850, lng: 80.2101, region: 'Chennai' },
  { name: 'Adyar', lat: 13.0012, lng: 80.2565, region: 'Chennai' },
  { name: 'Guindy', lat: 13.0067, lng: 80.2206, region: 'Chennai' },
  { name: 'Sholinganallur (OMR)', lat: 12.9010, lng: 80.2279, region: 'Chennai' },
  { name: 'Siruseri', lat: 12.8255, lng: 80.2185, region: 'Chennai' },
  { name: 'Tambaram', lat: 12.9249, lng: 80.1000, region: 'Chennai' },
  { name: 'Chennai Airport', lat: 12.9941, lng: 80.1709, region: 'Chennai' },
  { name: 'Porur', lat: 13.0382, lng: 80.1565, region: 'Chennai' },
  { name: 'Mahabalipuram', lat: 12.6208, lng: 80.1945, region: 'Tamil Nadu' },
  { name: 'Puducherry', lat: 11.9416, lng: 79.8083, region: 'Puducherry' },
  { name: 'Vellore', lat: 12.9165, lng: 79.1325, region: 'Tamil Nadu' },
  { name: 'Tirupati', lat: 13.6288, lng: 79.4192, region: 'Andhra Pradesh' },
  { name: 'Bengaluru', lat: 12.9716, lng: 77.5946, region: 'Karnataka' },
  { name: 'Tiruchirappalli', lat: 10.7905, lng: 78.7047, region: 'Tamil Nadu' },
  { name: 'Madurai', lat: 9.9252, lng: 78.1198, region: 'Tamil Nadu' },
];

// Flood-prone / waterlogging-prone areas used by the weather risk engine (sample values).
const FLOOD_RISK = {
  Velachery: 0.95, Pallikaranai: 0.95, 'T. Nagar': 0.75, Medavakkam: 0.8, Tambaram: 0.7, Perungudi: 0.7, Adyar: 0.6,
  Sholinganallur: 0.65, Koyambedu: 0.55, 'Anna Nagar': 0.4, Porur: 0.5, Mylapore: 0.5, Guindy: 0.5, Egmore: 0.45,
};

const HELPERS = [
  ['Meena R', '9876500000', 13.0102, 80.2210, 'Tata Ace EV pickup', ['bike_tow', 'tyre']],
  ['Siddharth K', '9876500101', 13.0450, 80.2400, 'Hyundai Ioniq 5', ['tyre', 'mechanic']],
  ['Farhan A', '9876500102', 12.9700, 80.2450, 'Mahindra Treo cargo', ['bike_tow', 'tyre']],
  ['Lakshmi P', '9876500103', 13.0800, 80.2150, 'Tata Nexon EV 45', ['tyre']],
  ['Vijay S', '9876500104', 12.9200, 80.2300, 'EV mechanic on a scooter', ['mechanic', 'tyre']],
  ['Divya M', '9876500105', 12.9500, 80.1500, 'Tata Ace EV pickup', ['bike_tow']],
  ['Rescue Van 07 (EasyEV Partner)', '9876500107', 13.0300, 80.2000, 'Flat-bed tow truck', ['van', 'tow', 'mechanic']],
  ['Rescue Van 12 (EasyEV Partner)', '9876500112', 12.9000, 80.2200, 'Flat-bed tow truck', ['van', 'tow', 'mechanic']],
];

const COMMUNITY = [
  ['Ramesh\'s Home Charger', 'Anna Nagar West', 13.0905, 80.2000, 7.4, 14, 30, '06:00–22:00', 4.7],
  ['Green Villa Garage', 'Adyar', 13.0060, 80.2500, 7.4, 13, 25, '07:00–21:00', 4.8],
  ['Kavya Apartments Visitor Bay', 'Velachery', 12.9820, 80.2250, 3.3, 12, 20, '08:00–20:00', 4.5],
  ['Sundar\'s Office Parking', 'Guindy', 13.0080, 80.2150, 11, 15, 30, '09:00–18:00', 4.6],
  ['OMR Villa 21', 'Thoraipakkam', 12.9400, 80.2350, 7.4, 13, 0, '00:00–23:59', 4.4],
  ['Lakeview Farmhouse Plug', 'Porur', 13.0350, 80.1600, 7.4, 12, 40, '06:00–23:00', 4.3],
  ['Besant Nagar Bungalow', 'Besant Nagar', 13.0010, 80.2660, 22, 16, 30, '07:00–22:00', 4.9],
  ['Tambaram Terrace Solar Plug', 'Tambaram East', 12.9280, 80.1200, 3.3, 10, 0, '06:00–19:00', 4.5],
];

const REVIEW_TEXT = [
  [5, 'Smooth session, charger started instantly.'], [4, 'Good spot, café next door while charging.'],
  [3, 'One charger was down but the other worked.'], [5, 'Clean, well lit, staff helpful.'],
  [4, 'Price is fair, slight queue in the evening.'], [2, 'Had to restart the session twice.'],
  [5, 'Solar canopy keeps the car cool. Love it.'], [4, 'Fast and reliable on my highway trip.'],
];

function minutesAgo(m) { return new Date(Date.now() - m * 60000).toISOString(); }

function seed() {
  const r = rng(20261209);
  const pick = (arr) => arr[Math.floor(r() * arr.length)];
  const stations = [];
  const statusPick = () => { const x = r(); return x < 0.55 ? 'available' : x < 0.8 ? 'occupied' : x < 0.9 ? 'reserved' : 'faulty'; };
  const amenityExtras = ['restroom', 'wifi', 'cafe', 'restaurant', 'mall', 'workplace', 'park', 'hotel'];

  const mkChargers = (sid, highway) => {
    const n = highway ? 2 + Math.floor(r() * 3) : 2 + Math.floor(r() * 5);
    const list = [];
    for (let i = 0; i < n; i++) {
      let c;
      const x = r();
      if (highway && i === 0) c = x < 0.5 ? { connector: 'CCS2', type: 'DC', powerKw: 60 } : { connector: 'CCS2', type: 'DC', powerKw: 120 };
      else if (highway) c = x < 0.45 ? { connector: 'CCS2', type: 'DC', powerKw: 60 } : x < 0.8 ? { connector: 'CCS2', type: 'DC', powerKw: 120 } : { connector: 'Type 2', type: 'AC', powerKw: 22 };
      else c = x < 0.3 ? { connector: 'CCS2', type: 'DC', powerKw: 30 } : x < 0.52 ? { connector: 'CCS2', type: 'DC', powerKw: 60 } : x < 0.6 ? { connector: 'CCS2', type: 'DC', powerKw: 120 } : x < 0.67 ? { connector: 'CHAdeMO', type: 'DC', powerKw: 50 } : x < 0.74 ? { connector: 'Bharat DC-001', type: 'DC', powerKw: 15 } : x < 0.88 ? { connector: 'Type 2', type: 'AC', powerKw: 22 } : { connector: 'Type 2', type: 'AC', powerKw: 7.4 };
      list.push({ id: `${sid}_c${i + 1}`, label: `C${i + 1}`, ...c, status: statusPick(), statusSource: 'operator' });
    }
    if (!list.some((c) => c.status === 'available')) list[0].status = 'available';
    return list;
  };

  const mkStation = (row, idx, highway) => {
    const [name, area, lat, lng, amenity] = row;
    const id = `st_${String(idx + 1).padStart(3, '0')}`;
    const provider = highway ? (r() < 0.6 ? 'voltway' : pick(['zapgrid', 'greencharge'])) : pick(PROVIDERS).id;
    const chargers = mkChargers(id, highway);
    const hasDc = chargers.some((c) => c.type === 'DC');
    const renewable = provider === 'greencharge' || r() < 0.3;
    const amen = new Set([amenity || 'restaurant', 'restroom']);
    for (let i = 0; i < 2; i++) if (r() < 0.5) amen.add(pick(amenityExtras));
    if (highway) { amen.add('restaurant'); amen.add('restroom'); }
    return {
      id, name, area, lat, lng, kind: highway ? 'highway' : 'city',
      address: `${name}, ${area}${highway ? '' : ', Chennai'}, Tamil Nadu`,
      provider, chargers,
      tariff: {
        perKwhDc: round(18 + r() * 6, 1), perKwhAc: round(11 + r() * 5, 1),
        serviceFee: pick([0, 10, 20, 30]), idleFeePerMin: 2, parkingFee: pick([0, 0, 20, 40]),
        offPeakDiscountPct: r() < 0.4 ? 20 : 0,
      },
      amenities: [...amen], primaryAmenity: amenity || 'restaurant', covered: r() < 0.45,
      renewable: renewable ? { solarPct: provider === 'greencharge' ? 100 : Math.round(40 + r() * 50), source: pick(['Rooftop solar', 'Solar canopy', 'Green tariff (wind)', 'Solar + battery storage']) } : null,
      reliability: { uptime30d: round(88 + r() * 11.8, 1), faults30d: Math.floor(r() * 7), successRate: round(85 + r() * 14, 1) },
      rating: round(3.6 + r() * 1.3, 1), reviewCount: 20 + Math.floor(r() * 400),
      queue: Math.floor(r() * (hasDc ? 4 : 2)), avgSessionMin: 30 + Math.floor(r() * 25),
      openHours: r() < 0.6 ? '24x7' : '06:00–23:00', phone: '+91 44 4000 ' + String(1000 + idx),
      active: true, createdAt: minutesAgo(60 * 24 * 200),
    };
  };
  CITY.forEach((row, i) => stations.push(mkStation(row, i, false)));
  HIGHWAY.forEach((row, i) => stations.push(mkStation([...row, 'restaurant'], CITY.length + i, true)));

  const reviews = [];
  stations.forEach((s) => {
    for (let i = 0; i < 3; i++) { const [rating, text] = pick(REVIEW_TEXT); reviews.push({ id: `rv_${s.id}_${i}`, stationId: s.id, userId: null, name: pick(['Karthik', 'Anitha', 'Rahul', 'Shalini', 'Imran', 'Deepa', 'Gokul', 'Nisha']), rating, text, createdAt: minutesAgo(60 * 24 * (2 + Math.floor(r() * 60))) }); }
  });

  const cat = (model) => VEHICLE_CATALOG.find((v) => v.model === model);
  const mkVehicle = (id, userId, model, reg, verified, soc) => {
    const c = cat(model) || VEHICLE_CATALOG[0];
    return { id, userId, ...c, nickname: c.model, regNo: reg, vin: 'MAT' + Math.floor(1e13 + r() * 8e13), soc, verification: verified ? { status: 'verified', regNo: reg, submittedAt: minutesAgo(60 * 24 * 40), reviewedAt: minutesAgo(60 * 24 * 39), docImage: null } : { status: 'not_submitted' }, purchaseYear: 2024, odometerKm: 18400, createdAt: minutesAgo(60 * 24 * 40) };
  };

  const users = [
    { id: 'u_demo', phone: '9876543210', name: 'Arun Kumar', email: 'arun.kumar@example.com', role: 'user', status: 'active', authProvider: 'phone', activeVehicleId: 'v_demo1', wallet: 1250, prefs: { cost: 3, time: 3, reliability: 2, battery: 2, green: 1, dailyTargetSoc: 80, preferredConnector: 'CCS2' }, budget: { daily: 300, weekly: 1200, monthly: 4000, alertPct: 80 }, linkedProviders: ['zapgrid', 'amphub', 'voltway'], helper: { enabled: false, capabilities: [], lat: null, lng: null }, emergencyContacts: [{ name: 'Priya Kumar', phone: '9876500011' }], location: { lat: 13.0067, lng: 80.2206 }, familyId: 'fam_demo', createdAt: minutesAgo(60 * 24 * 60) },
  ];
  const vehicles = [mkVehicle('v_demo1', 'u_demo', 'Nexon EV 45', 'TN 09 EV 4521', true, 42), mkVehicle('v_demo2', 'u_demo', 'Comet EV', 'TN 10 EV 0087', false, 65)];
  HELPERS.forEach(([name, phone, lat, lng, car, caps], i) => {
    const uid = `u_helper${i + 1}`;
    users.push({ id: uid, phone, name, email: null, role: caps.includes('van') ? 'partner' : 'user', status: 'active', authProvider: 'phone', activeVehicleId: null, wallet: 800, prefs: { cost: 3, time: 3, reliability: 2, battery: 2, green: 1, dailyTargetSoc: 80 }, budget: { daily: 0, weekly: 0, monthly: 3000, alertPct: 80 }, linkedProviders: ['zapgrid'], helper: { enabled: true, capabilities: caps, vehicle: car, lat, lng, rating: round(4.3 + r() * 0.7, 1), rescues: 3 + Math.floor(r() * 40), sim: i > 0, fee: caps.includes('van') ? 499 : 199 }, emergencyContacts: [], location: { lat, lng }, createdAt: minutesAgo(60 * 24 * 90) });
  });
  // Family members (seeded so the family account has data)
  users.push({ id: 'u_priya', phone: '9876500011', name: 'Priya Kumar', email: 'priya@example.com', role: 'user', status: 'active', authProvider: 'phone', activeVehicleId: 'v_priya', wallet: 400, prefs: { cost: 3, time: 3, reliability: 2, battery: 2, green: 1, dailyTargetSoc: 80 }, budget: { daily: 200, weekly: 800, monthly: 2500, alertPct: 80 }, linkedProviders: ['zapgrid'], helper: { enabled: false, capabilities: [] }, emergencyContacts: [], location: { lat: 13.04, lng: 80.23 }, familyId: 'fam_demo', createdAt: minutesAgo(60 * 24 * 50) });
  vehicles.push(mkVehicle('v_priya', 'u_priya', 'Tiago EV LR', 'TN 09 EV 7780', true, 58));
  vehicles.push(mkVehicle('v_meena', 'u_helper1', 'Atto 3', 'TN 07 EV 1212', true, 76));
  users.find((u) => u.id === 'u_helper1').activeVehicleId = 'v_meena';

  const families = [{ id: 'fam_demo', name: 'Kumar Family', ownerId: 'u_demo', sharedWallet: true, createdAt: minutesAgo(60 * 24 * 45), members: [
    { id: 'fm1', userId: 'u_demo', name: 'Arun Kumar', phone: '9876543210', role: 'owner', monthlyLimit: 0, status: 'active' },
    { id: 'fm2', userId: 'u_priya', name: 'Priya Kumar', phone: '9876500011', role: 'member', monthlyLimit: 2500, status: 'active' },
    { id: 'fm3', userId: null, name: 'Karthik Kumar', phone: '9876500012', role: 'member', monthlyLimit: 1500, status: 'invited' },
  ] }];

  // Charging history for the demo user + Priya
  const sessions = [], invoices = [], payments = [], walletTxns = [];
  let invNo = 1001;
  const cityStations = stations.filter((s) => s.kind === 'city');
  const mkHistory = (userId, vehicleId, count) => {
    const v = vehicles.find((x) => x.id === vehicleId);
    for (let i = 0; i < count; i++) {
      const s = pick(cityStations.concat(r() < 0.15 ? stations.filter((x) => x.kind === 'highway') : []));
      const ch = s.chargers.find((c) => v.connectors.includes(c.connector)) || s.chargers[0];
      const startSoc = 15 + Math.floor(r() * 30), endSoc = 70 + Math.floor(r() * 20);
      const energy = round((v.batteryKwh * (endSoc - startSoc)) / 100 / (ch.type === 'DC' ? 0.93 : 0.9), 2);
      const rate = ch.type === 'DC' ? s.tariff.perKwhDc : s.tariff.perKwhAc;
      const power = Math.min(ch.powerKw, ch.type === 'DC' ? v.maxDcKw || v.maxAcKw : v.maxAcKw);
      const minutes = Math.round((energy / Math.max(power * 0.85, 1)) * 60);
      const energyCost = round(energy * rate), service = s.tariff.serviceFee, sub = round(energyCost + service), gst = round(sub * 0.18), total = round(sub + gst);
      const ended = new Date(Date.now() - (2 + i * (60 / count)) * 24 * 3600 * 1000 - r() * 8 * 3600 * 1000);
      const started = new Date(ended.getTime() - minutes * 60000);
      const sid = `ses_h_${userId}_${i}`, iid = `inv_h_${userId}_${i}`, pid = `pay_h_${userId}_${i}`;
      const method = pick(['wallet', 'upi', 'card']);
      sessions.push({ id: sid, userId, vehicleId, stationId: s.id, chargerId: ch.id, connector: ch.connector, chargerType: ch.type, powerKw: power, startSoc, targetSoc: endSoc, endSoc, energyKwh: energy, minutes, ratePerKwh: rate, energyCost, serviceFee: service, idleFee: 0, gst, total, status: 'completed', startedAt: started.toISOString(), endedAt: ended.toISOString(), invoiceId: iid, renewablePct: s.renewable ? s.renewable.solarPct : 0, bookingId: null });
      invoices.push({ id: iid, number: `EEV/26-27/${invNo++}`, userId, kind: 'charging', refId: sid, stationId: s.id, lines: [{ label: `Energy ${energy} kWh × ₹${rate}`, amount: energyCost }, { label: 'Service fee', amount: service }], subtotal: sub, cgst: round(gst / 2), sgst: round(gst / 2), total, method, paymentId: pid, createdAt: ended.toISOString() });
      payments.push({ id: pid, userId, purpose: 'charging', refId: sid, amount: total, method, status: 'success', gatewayRef: 'SIM' + Math.floor(1e9 + r() * 9e9), createdAt: ended.toISOString() });
      if (method === 'wallet') walletTxns.push({ id: `wt_h_${userId}_${i}`, userId, type: 'debit', amount: total, note: `Charging at ${s.name}`, createdAt: ended.toISOString() });
    }
  };
  mkHistory('u_demo', 'v_demo1', 16);
  mkHistory('u_priya', 'v_priya', 7);
  walletTxns.push({ id: 'wt_top1', userId: 'u_demo', type: 'credit', amount: 2000, note: 'Wallet top-up (UPI)', createdAt: minutesAgo(60 * 24 * 30) });

  // One upcoming booking for the demo user
  const bSt = stations[0]; const bCh = bSt.chargers.find((c) => c.connector === 'CCS2') || bSt.chargers[0];
  const start = new Date(); start.setMinutes(start.getMinutes() < 30 ? 30 : 60, 0, 0); start.setHours(start.getHours() + 3);
  const bookings = [{ id: 'bk_demo1', code: 'EEV-7Q2K', userId: 'u_demo', vehicleId: 'v_demo1', stationId: bSt.id, chargerId: bCh.id, connector: bCh.connector, startAt: start.toISOString(), durationMin: 60, targetSoc: 80, status: 'confirmed', reservationFee: 50, paymentId: 'pay_bk1', estimate: null, createdAt: minutesAgo(120), history: [{ at: minutesAgo(120), action: 'created' }] }];
  payments.push({ id: 'pay_bk1', userId: 'u_demo', purpose: 'reservation', refId: 'bk_demo1', amount: 50, method: 'wallet', status: 'success', gatewayRef: 'SIM5550001', createdAt: minutesAgo(120) });
  invoices.push({ id: 'inv_bk1', number: `EEV/26-27/${invNo++}`, userId: 'u_demo', kind: 'reservation', refId: 'bk_demo1', stationId: bSt.id, lines: [{ label: 'Reservation fee (adjusted in session)', amount: 42.37 }], subtotal: 42.37, cgst: 3.81, sgst: 3.82, total: 50, method: 'wallet', paymentId: 'pay_bk1', createdAt: minutesAgo(120) });

  const community = COMMUNITY.map(([name, area, lat, lng, kw, rate, fee, hours, rating], i) => ({
    id: `cc_${i + 1}`, hostId: i === 0 ? 'u_helper4' : `u_host${i + 1}`, hostName: name.split("'")[0].replace(' Home Charger', '') || 'Host', name, area, lat, lng, connector: 'Type 2', powerKw: kw, perKwh: rate, bookingFee: fee, hours, rating, reviewCount: 5 + Math.floor(r() * 40), approved: i !== 7 ? true : false, solar: name.toLowerCase().includes('solar'), notes: 'Gated parking, host will guide you in. Please book at least 1 hour ahead.', createdAt: minutesAgo(60 * 24 * (10 + i)),
  }));

  const notifications = [
    { id: 'n1', userId: 'u_demo', type: 'booking', title: 'Booking confirmed', body: `${bSt.name} · ${bCh.label} reserved for you.`, read: false, createdAt: minutesAgo(120) },
    { id: 'n2', userId: 'u_demo', type: 'weather', title: 'Heavy rain expected this evening', body: 'Waterlogging likely around Velachery and Pallikaranai after 5 PM. Plan your drive window.', read: false, createdAt: minutesAgo(90) },
    { id: 'n3', userId: 'u_demo', type: 'budget', title: 'Budget check', body: 'You have used 62% of your monthly charging budget.', read: true, createdAt: minutesAgo(60 * 24 * 2) },
  ];

  const faults = [
    { id: 'flt_1', stationId: 'st_004', chargerId: 'st_004_c1', userId: 'u_priya', category: 'not_starting', note: 'Session does not start, screen frozen.', status: 'open', createdAt: minutesAgo(300) },
    { id: 'flt_2', stationId: 'st_010', chargerId: 'st_010_c2', userId: 'u_demo', category: 'payment', note: 'Card reader not working.', status: 'in_progress', createdAt: minutesAgo(60 * 26) },
  ];

  return {
    version: VERSION, seededAt: new Date().toISOString(), counters: { invoice: invNo, booking: 100 },
    providers: PROVIDERS, catalog: VEHICLE_CATALOG, places: PLACES, floodRisk: FLOOD_RISK,
    stations, reviews, users, vehicles, families, sessions, invoices, payments, walletTxns, bookings, community,
    communityBookings: [], swapModels: SWAP_MODELS, swapPacks: SWAP_PACKS, swapRequests: [], notifications, faults, queue: [], rescue: [], otps: [], sos: [],
  };
}
seed.VERSION = VERSION;
module.exports = seed;
