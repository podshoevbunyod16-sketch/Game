// Original silhouettes, not measurements of real-world vehicles. Simulation balance is separate.
export const TANK_VISUALS = Object.freeze({
  tank: { length: 58, width: 38, turretLength: 25, turretWidth: 23 },
  light_tank: { length: 48, width: 32, turretLength: 20, turretWidth: 18 },
  siege_tank: { length: 66, width: 37, turretLength: 30, turretWidth: 22 },
  aa_tank: { length: 56, width: 36, turretLength: 21, turretWidth: 21 },
  flame_tank: { length: 57, width: 41, turretLength: 22, turretWidth: 26 },
  heavy_tank: { length: 69, width: 46, turretLength: 33, turretWidth: 31 },
  rocket_tank: { length: 61, width: 40, turretLength: 27, turretWidth: 27 },
  shock_tank: { length: 60, width: 40, turretLength: 25, turretWidth: 25 },
  rail_tank: { length: 68, width: 41, turretLength: 33, turretWidth: 24 }
});
export const LIGHTING = Object.freeze({
  day: { label: 'ДНЕВНОЙ СВЕТ', sun: '#ffe4bb', intensity: 3.1, sky: '#d2e6fa', ground: '#5d5545', ambient: 2.0, elevation: 1200, exposure: 1.12, environment: .5 },
  overcast: { label: 'ОБЛАЧНО', sun: '#dce8ed', intensity: 1.0, sky: '#c6d7e4', ground: '#616762', ambient: 2.5, elevation: 1500, exposure: 1.18, environment: .65 },
  sunset: { label: 'ЗАКАТ', sun: '#ffc18b', intensity: 3.0, sky: '#90a6cf', ground: '#4e443c', ambient: 1.25, elevation: 580, exposure: 1.15, environment: .38 }
});
