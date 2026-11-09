"""ChemCal built-in catalogue: the single source for the four formula packs.

Each entry's worked example carries a `reference` function written here,
independently of the engine, with every unit conversion done by hand. The
generator evaluates it to produce the expected answer stored in the Dart
data, and the Dart tests require the engine -- reading only the expression
text -- to reproduce it. Two code paths agreeing is the check.
"""
import math

R = 8.314462618          # J/(mol K), exact
G0 = 9.80665             # m/s2, exact
MMHG = 133.322387415     # Pa
CP = 1e-3                # Pa s per cP


def bisect(f, lo, hi, tol=1e-15, n=400):
    flo = f(lo)
    for _ in range(n):
        mid = (lo + hi) / 2
        fm = f(mid)
        if (fm < 0) == (flo < 0):
            lo, flo = mid, fm
        else:
            hi = mid
        if hi - lo <= tol * max(abs(mid), 1e-300):
            break
    return (lo + hi) / 2


def V(symbol, unit, name='', default=None):
    return {'symbol': symbol, 'unit': unit, 'name': name, 'default': default}


def E(id, name, category, expression, variables, citation, validity, unknown,
      inputs, unit, reference, description='', rel_tol=1e-9, version=1):
    return {
        'id': id, 'version': version, 'name': name, 'category': category,
        'description': description, 'expression': expression,
        'variables': variables, 'citation': citation, 'validity': validity,
        'example': {'unknown': unknown, 'inputs': inputs, 'unit': unit,
                    'rel_tol': rel_tol, 'reference': reference},
    }


FOGLER = 'Fogler, Elements of Chemical Reaction Engineering, 5th ed.'
PERRY = "Green & Southard (eds.), Perry's Chemical Engineers' Handbook, 9th ed."
INCROPERA = 'Bergman, Lavine, Incropera & DeWitt, Fundamentals of Heat and Mass Transfer, 7th ed.'
SVNA = 'Smith, Van Ness, Abbott & Swihart, Introduction to Chemical Engineering Thermodynamics, 8th ed.'
MSH = 'McCabe, Smith & Harriott, Unit Operations of Chemical Engineering, 7th ed.'
WHITE = 'White, Fluid Mechanics, 8th ed.'
ATKINS = 'Atkins & de Paula, Physical Chemistry, 11th ed.'
HARRIS = 'Harris, Quantitative Chemical Analysis, 9th ed., acid-base equilibria'
SWAMEE = 'Swamee & Jain, J. Hydraulics Div. ASCE 102(HY5), 1976'
FELDER_B = 'Felder, Rousseau & Bullard, Elementary Principles of Chemical Processes, 4th ed., App. B (Antoine constants, mmHg and °C)'
FELDER = 'Felder, Rousseau & Bullard, Elementary Principles of Chemical Processes, 4th ed.'


STOICHIOMETRY = [
    E('stoich.moles_from_mass', 'Moles from mass', 'Amount of substance',
      'n = m / M',
      [V('n', 'mol', 'Amount'), V('m', 'g', 'Mass'), V('M', 'g/mol', 'Molar mass')],
      FELDER + ', ch. 3', 'Any pure substance.',
      'n', {'m': (49.036, 'g'), 'M': (98.072, 'g/mol')}, 'mol',
      lambda i: i['m'] / i['M']),
    E('stoich.molarity', 'Molarity', 'Solutions',
      'c = n / V',
      [V('c', 'mol/L', 'Molar concentration'), V('n', 'mol', 'Amount of solute'),
       V('V', 'L', 'Volume of solution')],
      ATKINS + ', ch. 5', 'Volume is of the solution, not the solvent.',
      'c', {'n': (0.25, 'mol'), 'V': (500, 'mL')}, 'mol/L',
      lambda i: i['n'] / (i['V'] / 1000)),
    E('stoich.molality', 'Molality', 'Solutions',
      'b = n / ms',
      [V('b', 'mol/kg', 'Molality'), V('n', 'mol', 'Amount of solute'),
       V('ms', 'kg', 'Mass of solvent')],
      ATKINS + ', ch. 5', 'Mass is of the solvent only; independent of temperature.',
      'b', {'n': (0.5, 'mol'), 'ms': (250, 'g')}, 'mol/kg',
      lambda i: i['n'] / (i['ms'] / 1000)),
    E('stoich.dilution', 'Dilution', 'Solutions',
      'c1 * V1 = c2 * V2',
      [V('c1', 'mol/L', 'Stock concentration'), V('V1', 'mL', 'Stock volume'),
       V('c2', 'mol/L', 'Final concentration'), V('V2', 'mL', 'Final volume')],
      FELDER + ', ch. 4', 'Amount of solute is conserved; volumes need not be additive.',
      'V1', {'c1': (12, 'mol/L'), 'c2': (0.5, 'mol/L'), 'V2': (1, 'L')}, 'mL',
      lambda i: i['c2'] * i['V2'] * 1000 / i['c1']),
    E('stoich.mass_fraction', 'Mass fraction', 'Composition',
      'w = mi / mt',
      [V('w', '1', 'Mass fraction', 0.5), V('mi', 'kg', 'Mass of component'),
       V('mt', 'kg', 'Total mass')],
      FELDER + ', ch. 3', 'Fractions of all components sum to 1.',
      'w', {'mi': (12.5, 'g'), 'mt': (0.2, 'kg')}, '1',
      lambda i: (i['mi'] / 1000) / i['mt']),
    E('stoich.ppm', 'Parts per million (mass)', 'Composition',
      'ppm = 1e6 * mi / mt',
      [V('ppm', '1', 'Concentration, ppm by mass'), V('mi', 'mg', 'Mass of trace component'),
       V('mt', 'kg', 'Total mass')],
      FELDER + ', ch. 3', 'By mass. For dilute aqueous solutions, 1 ppm is about 1 mg/L.',
      'ppm', {'mi': (3.2, 'mg'), 'mt': (2, 'kg')}, '1',
      lambda i: 1e6 * (i['mi'] * 1e-6) / i['mt']),
    E('stoich.percent_yield', 'Percent yield', 'Reactions',
      'Y = 100 * ma / mth',
      [V('Y', '1', 'Percent yield'), V('ma', 'g', 'Actual yield'),
       V('mth', 'g', 'Theoretical yield')],
      FELDER + ', ch. 4', 'Both yields of the same product, in the same basis.',
      'Y', {'ma': (41.3, 'g'), 'mth': (49.036, 'g')}, '1',
      lambda i: 100 * i['ma'] / i['mth']),
    E('stoich.normality', 'Normality', 'Solutions',
      'N = c * z',
      [V('N', 'mol/L', 'Normality (equivalents per litre)'), V('c', 'mol/L', 'Molarity'),
       V('z', '1', 'Equivalents per mole')],
      HARRIS, 'z depends on the reaction (e.g. 2 for H2SO4 in full neutralisation).',
      'N', {'c': (0.5, 'mol/L'), 'z': (2, '1')}, 'mol/L',
      lambda i: i['c'] * i['z']),
    E('stoich.ph', 'pH from hydrogen ion concentration', 'Acids and bases',
      'pH = -log10(inUnit(cH, "mol/L"))',
      [V('pH', '1', 'pH'), V('cH', 'mol/L', 'H+ concentration', 1e-7)],
      HARRIS, 'Ideal (activity = concentration); dilute solutions.',
      'pH', {'cH': (3.2e-4, 'mol/L')}, '1',
      lambda i: -math.log10(i['cH'])),
    E('stoich.ph_poh', 'pH and pOH', 'Acids and bases',
      'pH + pOH = pKw',
      [V('pH', '1', 'pH'), V('pOH', '1', 'pOH'), V('pKw', '1', 'pKw of water', 14)],
      HARRIS, 'pKw = 14.00 at 25 °C only; it falls to about 13.26 at 50 °C.',
      'pOH', {'pH': (3.49, '1'), 'pKw': (14, '1')}, '1',
      lambda i: i['pKw'] - i['pH']),
    E('stoich.henderson', 'Henderson–Hasselbalch', 'Acids and bases',
      'pH = pKa + log10(cA / cHA)',
      [V('pH', '1', 'pH'), V('pKa', '1', 'pKa'), V('cA', 'mol/L', 'Conjugate base'),
       V('cHA', 'mol/L', 'Weak acid')],
      HARRIS, 'Buffers with both forms present well above 1e-3 mol/L.',
      'pH', {'pKa': (4.76, '1'), 'cA': (0.15, 'mol/L'), 'cHA': (0.10, 'mol/L')}, '1',
      lambda i: i['pKa'] + math.log10(i['cA'] / i['cHA'])),
    E('stoich.ideal_gas', 'Ideal gas law', 'Gases',
      'P * V = n * R * T',
      [V('P', 'kPa', 'Pressure'), V('V', 'm3', 'Volume'), V('n', 'mol', 'Amount'),
       V('T', 'K', 'Temperature')],
      SVNA + ', volumetric properties of pure fluids', 'Low pressure, well above the critical temperature (Z ≈ 1).',
      'V', {'P': (101.325, 'kPa'), 'n': (1, 'mol'), 'T': (0, '°C')}, 'L',
      lambda i: 1 * R * 273.15 / 101325 * 1000),
    E('stoich.real_gas', 'Real gas (compressibility factor)', 'Gases',
      'P * V = Z * n * R * T',
      [V('P', 'bar', 'Pressure'), V('V', 'm3', 'Volume'), V('Z', '1', 'Compressibility factor', 1),
       V('n', 'mol', 'Amount'), V('T', 'K', 'Temperature')],
      SVNA + ', volumetric properties of pure fluids', 'Z from a generalised chart or an equation of state.',
      'P', {'V': (0.01, 'm3'), 'Z': (0.92, '1'), 'n': (20, 'mol'), 'T': (350, 'K')}, 'bar',
      lambda i: i['Z'] * i['n'] * R * i['T'] / i['V'] / 1e5),
    E('stoich.density', 'Density', 'Properties',
      'rho = m / V',
      [V('rho', 'kg/m3', 'Density'), V('m', 'kg', 'Mass'), V('V', 'm3', 'Volume')],
      FELDER + ', ch. 3', 'Bulk density for solids includes voids.',
      'rho', {'m': (1.84, 'kg'), 'V': (1, 'L')}, 'kg/m3',
      lambda i: i['m'] / (i['V'] / 1000)),
]


def colebrook_ref(i):
    eps, d, re = i['eps'] * 1e-3, i['D'] * 1e-3, i['Re']
    g = lambda f: 1 / math.sqrt(f) + 2 * math.log10(eps / (3.7 * d) + 2.51 / (re * math.sqrt(f)))
    return bisect(g, 1e-4, 1.0)


FLUIDS = [
    E('fluids.reynolds', 'Reynolds number', 'Dimensionless groups',
      'Re = rho * v * D / mu',
      [V('Re', '1', 'Reynolds number'), V('rho', 'kg/m3', 'Density'),
       V('v', 'm/s', 'Mean velocity'), V('D', 'm', 'Diameter'), V('mu', 'Pa*s', 'Dynamic viscosity')],
      WHITE + ', ch. 6', 'Pipe flow: laminar below about 2300, turbulent above about 4000.',
      'Re', {'rho': (998, 'kg/m3'), 'v': (2, 'm/s'), 'D': (50, 'mm'), 'mu': (1.002, 'cP')}, '1',
      lambda i: i['rho'] * i['v'] * i['D'] / 1000 / (i['mu'] * CP)),
    E('fluids.prandtl', 'Prandtl number', 'Dimensionless groups',
      'Pr = cp * mu / k',
      [V('Pr', '1', 'Prandtl number'), V('cp', 'J/(kg*K)', 'Specific heat'),
       V('mu', 'Pa*s', 'Dynamic viscosity'), V('k', 'W/(m*K)', 'Thermal conductivity')],
      INCROPERA + ', ch. 6', 'Fluid properties at the film temperature.',
      'Pr', {'cp': (4.18, 'kJ/(kg*K)'), 'mu': (1.002, 'cP'), 'k': (0.598, 'W/(m*K)')}, '1',
      lambda i: i['cp'] * 1000 * i['mu'] * CP / i['k']),
    E('fluids.schmidt', 'Schmidt number', 'Dimensionless groups',
      'Sc = mu / (rho * DAB)',
      [V('Sc', '1', 'Schmidt number'), V('mu', 'Pa*s', 'Dynamic viscosity'),
       V('rho', 'kg/m3', 'Density'), V('DAB', 'm2/s', 'Diffusivity of A in B')],
      INCROPERA + ', ch. 6', 'Mass-transfer analogue of Prandtl; properties at film conditions.',
      'Sc', {'mu': (1.002, 'cP'), 'rho': (998, 'kg/m3'), 'DAB': (2.1e-9, 'm2/s')}, '1',
      lambda i: i['mu'] * CP / (i['rho'] * i['DAB'])),
    E('fluids.sherwood', 'Sherwood number', 'Dimensionless groups',
      'Sh = kc * L / DAB',
      [V('Sh', '1', 'Sherwood number'), V('kc', 'm/s', 'Mass-transfer coefficient'),
       V('L', 'm', 'Characteristic length'), V('DAB', 'm2/s', 'Diffusivity of A in B')],
      INCROPERA + ', ch. 6', 'Mass-transfer analogue of Nusselt; L is the diameter for pipes.',
      'kc', {'Sh': (450, '1'), 'L': (25, 'mm'), 'DAB': (2.1e-9, 'm2/s')}, 'm/s',
      lambda i: i['Sh'] * i['DAB'] / (i['L'] / 1000)),
    E('fluids.kinematic_viscosity', 'Kinematic viscosity', 'Properties',
      'nu = mu / rho',
      [V('nu', 'm2/s', 'Kinematic viscosity'), V('mu', 'Pa*s', 'Dynamic viscosity'),
       V('rho', 'kg/m3', 'Density')],
      WHITE + ', ch. 1', 'Same temperature for both properties.',
      'nu', {'mu': (1.002, 'cP'), 'rho': (998, 'kg/m3')}, 'm2/s',
      lambda i: i['mu'] * CP / i['rho']),
    E('fluids.volumetric_flow', 'Volumetric flow in a pipe', 'Pipe flow',
      'Q = v * pi * D^2 / 4',
      [V('Q', 'm3/s', 'Volumetric flow'), V('v', 'm/s', 'Mean velocity'), V('D', 'm', 'Inside diameter')],
      WHITE + ', ch. 3', 'Full circular pipe; v is the area-averaged velocity.',
      'Q', {'v': (2, 'm/s'), 'D': (50, 'mm')}, 'm3/h',
      lambda i: i['v'] * math.pi * (i['D'] / 1000) ** 2 / 4 * 3600),
    E('fluids.darcy_weisbach', 'Darcy–Weisbach pressure drop', 'Pipe flow',
      'dP = f * (L / D) * rho * v^2 / 2',
      [V('dP', 'Pa', 'Frictional pressure drop'), V('f', '1', 'Darcy friction factor'),
       V('L', 'm', 'Pipe length'), V('D', 'm', 'Inside diameter'), V('rho', 'kg/m3', 'Density'),
       V('v', 'm/s', 'Mean velocity')],
      WHITE + ', ch. 6', 'Fully developed flow; Darcy (not Fanning) friction factor.',
      'dP', {'f': (0.0201, '1'), 'L': (100, 'm'), 'D': (100, 'mm'), 'rho': (998, 'kg/m3'),
             'v': (1.5, 'm/s')}, 'kPa',
      lambda i: i['f'] * (i['L'] / (i['D'] / 1000)) * i['rho'] * i['v'] ** 2 / 2 / 1000),
    E('fluids.colebrook', 'Colebrook–White friction factor', 'Pipe flow',
      '1 / sqrt(f) = -2 * log10(eps / (3.7 * D) + 2.51 / (Re * sqrt(f)))',
      [V('f', '1', 'Darcy friction factor', 0.02), V('eps', 'm', 'Absolute roughness'),
       V('D', 'm', 'Inside diameter'), V('Re', '1', 'Reynolds number')],
      WHITE + ', ch. 6', 'Turbulent flow, Re > 4000. Implicit in f; solved numerically.',
      'f', {'eps': (0.045, 'mm'), 'D': (100, 'mm'), 'Re': (1e5, '1')}, '1',
      colebrook_ref, rel_tol=1e-8),
    E('fluids.swamee_jain', 'Swamee–Jain friction factor', 'Pipe flow',
      # Written as 1/sqrt(f) = -2 log10(...) rather than f = 0.25/log10(...)^2:
      # the same equation, but with a single root, so solving for D, Re or
      # eps cannot pick the unphysical branch of the square.
      '1 / sqrt(f) = -2 * log10(eps / (3.7 * D) + 5.74 / Re^0.9)',
      [V('f', '1', 'Darcy friction factor'), V('eps', 'm', 'Absolute roughness'),
       V('D', 'm', 'Inside diameter'), V('Re', '1', 'Reynolds number')],
      SWAMEE, 'Explicit fit to Colebrook within about 1% for 5000 < Re < 1e8 and 1e-6 < eps/D < 1e-2.',
      'f', {'eps': (0.045, 'mm'), 'D': (100, 'mm'), 'Re': (1e5, '1')}, '1',
      lambda i: 0.25 / math.log10(i['eps'] / (3.7 * i['D']) + 5.74 / i['Re'] ** 0.9) ** 2,
      version=2),
    E('fluids.laminar_friction', 'Laminar friction factor', 'Pipe flow',
      'f = 64 / Re',
      [V('f', '1', 'Darcy friction factor'), V('Re', '1', 'Reynolds number')],
      WHITE + ', ch. 6', 'Laminar flow in a circular pipe, Re < 2300.',
      'f', {'Re': (1500, '1')}, '1',
      lambda i: 64 / i['Re']),
    E('fluids.hagen_poiseuille', 'Hagen–Poiseuille pressure drop', 'Pipe flow',
      'dP = 128 * mu * L * Q / (pi * D^4)',
      [V('dP', 'Pa', 'Pressure drop'), V('mu', 'Pa*s', 'Dynamic viscosity'), V('L', 'm', 'Length'),
       V('Q', 'm3/s', 'Volumetric flow'), V('D', 'm', 'Inside diameter')],
      WHITE + ', ch. 6', 'Laminar, fully developed, Newtonian, Re < 2300.',
      'dP', {'mu': (50, 'cP'), 'L': (10, 'm'), 'Q': (0.5, 'L/min'), 'D': (10, 'mm')}, 'kPa',
      lambda i: 128 * i['mu'] * CP * i['L'] * (i['Q'] / 1000 / 60) / (math.pi * (i['D'] / 1000) ** 4) / 1000),
    E('fluids.bernoulli', 'Bernoulli (with elevation)', 'Energy balance',
      'P1 + rho * g0 * z1 + rho * v1^2 / 2 = P2 + rho * g0 * z2 + rho * v2^2 / 2',
      [V('P1', 'Pa', 'Pressure at 1'), V('rho', 'kg/m3', 'Density'), V('z1', 'm', 'Elevation at 1'),
       V('v1', 'm/s', 'Velocity at 1'), V('P2', 'Pa', 'Pressure at 2', 100000), V('z2', 'm', 'Elevation at 2'),
       V('v2', 'm/s', 'Velocity at 2')],
      WHITE + ', ch. 3', 'Steady, incompressible, inviscid flow along a streamline; no pump or friction.',
      'P2', {'P1': (250, 'kPa'), 'rho': (998, 'kg/m3'), 'z1': (0, 'm'), 'v1': (1.5, 'm/s'),
             'z2': (12, 'm'), 'v2': (3, 'm/s')}, 'kPa',
      lambda i: (i['P1'] * 1000 + i['rho'] * G0 * i['z1'] + i['rho'] * i['v1'] ** 2 / 2
                 - i['rho'] * G0 * i['z2'] - i['rho'] * i['v2'] ** 2 / 2) / 1000),
    E('fluids.pump_power', 'Pump shaft power', 'Pumps',
      'Pw = rho * g0 * Q * H / eta',
      [V('Pw', 'W', 'Shaft power'), V('rho', 'kg/m3', 'Density'), V('Q', 'm3/s', 'Volumetric flow'),
       V('H', 'm', 'Total head'), V('eta', '1', 'Pump efficiency', 0.7)],
      MSH + ', ch. 8', 'eta is the pump efficiency as a fraction (0.7, not 70).',
      'Pw', {'rho': (998, 'kg/m3'), 'Q': (50, 'm3/h'), 'H': (35, 'm'), 'eta': (0.72, '1')}, 'kW',
      lambda i: i['rho'] * G0 * i['Q'] / 3600 * i['H'] / i['eta'] / 1000),
    E('fluids.npsh_available', 'NPSH available', 'Pumps',
      'NPSHa = (Ps - Pv) / (rho * g0) + vs^2 / (2 * g0)',
      [V('NPSHa', 'm', 'NPSH available'), V('Ps', 'Pa', 'Absolute pressure at suction'),
       V('Pv', 'Pa', 'Vapour pressure at pumping temperature'), V('rho', 'kg/m3', 'Density'),
       V('vs', 'm/s', 'Velocity at suction')],
      MSH + ', ch. 8', 'Ps is absolute, at the pump suction flange. Must exceed the pump\'s NPSH required with margin.',
      'NPSHa', {'Ps': (1.2, 'bar'), 'Pv': (7.38, 'kPa'), 'rho': (992, 'kg/m3'), 'vs': (1.8, 'm/s')}, 'm',
      lambda i: (i['Ps'] * 1e5 - i['Pv'] * 1000) / (i['rho'] * G0) + i['vs'] ** 2 / (2 * G0)),
    E('fluids.stokes', 'Stokes terminal settling velocity', 'Particles',
      'vt = g0 * (rhop - rhof) * d^2 / (18 * mu)',
      [V('vt', 'm/s', 'Terminal velocity'), V('rhop', 'kg/m3', 'Particle density'),
       V('rhof', 'kg/m3', 'Fluid density'), V('d', 'm', 'Particle diameter'), V('mu', 'Pa*s', 'Fluid viscosity')],
      PERRY + ', sec. 6', 'Spherical particles, particle Reynolds number below about 0.3.',
      'vt', {'rhop': (2650, 'kg/m3'), 'rhof': (998, 'kg/m3'), 'd': (0.05, 'mm'), 'mu': (1.002, 'cP')}, 'mm/s',
      lambda i: G0 * (i['rhop'] - i['rhof']) * (i['d'] / 1000) ** 2 / (18 * i['mu'] * CP) * 1000),
]


def flash_ref(i):
    z1, k1, k2 = i['z1'], i['K1'], i['K2']
    z2 = 1 - z1
    g = lambda v: z1 * (k1 - 1) / (1 + v * (k1 - 1)) + z2 * (k2 - 1) / (1 + v * (k2 - 1))
    return bisect(g, 1e-9, 1 - 1e-9)


def eff_ntu_ref(i):
    ntu, cr = i['NTU'], i['Cr']
    e = math.exp(-ntu * (1 - cr))
    return (1 - e) / (1 - cr * e)


HEAT = [
    E('heat.sensible', 'Sensible heat', 'Heat duty',
      'Q = m * cp * dT',
      [V('Q', 'J', 'Heat'), V('m', 'kg', 'Mass'), V('cp', 'J/(kg*K)', 'Specific heat'),
       V('dT', 'ΔK', 'Temperature change')],
      FELDER + ', ch. 8', 'No phase change; cp roughly constant over the range.',
      'Q', {'m': (25, 'kg'), 'cp': (4.18, 'kJ/(kg*K)'), 'dT': (60, 'Δ°C')}, 'MJ',
      lambda i: i['m'] * i['cp'] * 1000 * i['dT'] / 1e6),
    E('heat.duty_rate', 'Heat duty (flowing stream)', 'Heat duty',
      'Qd = mdot * cp * dT',
      [V('Qd', 'W', 'Heat duty'), V('mdot', 'kg/s', 'Mass flow'), V('cp', 'J/(kg*K)', 'Specific heat'),
       V('dT', 'ΔK', 'Temperature change')],
      FELDER + ', ch. 8', 'Steady flow, no phase change.',
      'Qd', {'mdot': (12000, 'kg/h'), 'cp': (4.18, 'kJ/(kg*K)'), 'dT': (35, 'Δ°C')}, 'kW',
      lambda i: i['mdot'] / 3600 * i['cp'] * 1000 * i['dT'] / 1000),
    E('heat.latent', 'Latent heat', 'Heat duty',
      'Q = m * hfg',
      [V('Q', 'J', 'Heat'), V('m', 'kg', 'Mass changing phase'), V('hfg', 'J/kg', 'Latent heat')],
      FELDER + ', ch. 8', 'At constant pressure; hfg at the saturation temperature.',
      'Q', {'m': (5, 'kg'), 'hfg': (2257, 'kJ/kg')}, 'MJ',
      lambda i: i['m'] * i['hfg'] * 1000 / 1e6),
    E('heat.conduction', 'Fourier conduction through a wall', 'Conduction',
      'Qd = k * A * dT / x',
      [V('Qd', 'W', 'Heat flow'), V('k', 'W/(m*K)', 'Thermal conductivity'), V('A', 'm2', 'Area'),
       V('dT', 'ΔK', 'Temperature difference across the wall'), V('x', 'm', 'Thickness')],
      INCROPERA + ', ch. 3', 'Steady, one-dimensional, constant k, no heat generation.',
      'Qd', {'k': (0.04, 'W/(m*K)'), 'A': (12, 'm2'), 'dT': (150, 'Δ°C'), 'x': (50, 'mm')}, 'W',
      lambda i: i['k'] * i['A'] * i['dT'] / (i['x'] / 1000)),
    E('heat.overall_u_wall', 'Overall coefficient, plane wall', 'Exchangers',
      '1 / U = 1 / hi + x / k + 1 / ho',
      [V('U', 'W/(m2*K)', 'Overall coefficient'), V('hi', 'W/(m2*K)', 'Inside film coefficient'),
       V('x', 'm', 'Wall thickness'), V('k', 'W/(m*K)', 'Wall conductivity'),
       V('ho', 'W/(m2*K)', 'Outside film coefficient')],
      INCROPERA + ', ch. 11', 'Thin wall (plane approximation); clean surfaces, no fouling.',
      'U', {'hi': (1500, 'W/(m2*K)'), 'x': (2, 'mm'), 'k': (16, 'W/(m*K)'), 'ho': (800, 'W/(m2*K)')}, 'W/(m2*K)',
      lambda i: 1 / (1 / i['hi'] + i['x'] / 1000 / i['k'] + 1 / i['ho'])),
    E('heat.lmtd', 'Log-mean temperature difference', 'Exchangers',
      'LMTD = (dT1 - dT2) / ln(dT1 / dT2)',
      [V('LMTD', 'ΔK', 'Log-mean temperature difference'), V('dT1', 'ΔK', 'Terminal difference at one end'),
       V('dT2', 'ΔK', 'Terminal difference at the other end')],
      INCROPERA + ', ch. 11', 'dT1 ≠ dT2; for equal terminal differences the LMTD equals either.',
      'LMTD', {'dT1': (60, 'Δ°C'), 'dT2': (25, 'Δ°C')}, 'Δ°C',
      lambda i: (i['dT1'] - i['dT2']) / math.log(i['dT1'] / i['dT2'])),
    E('heat.exchanger_area', 'Heat exchanger duty', 'Exchangers',
      'Qd = U * A * F * LMTD',
      [V('Qd', 'W', 'Duty'), V('U', 'W/(m2*K)', 'Overall coefficient'), V('A', 'm2', 'Area'),
       V('F', '1', 'LMTD correction factor', 1), V('LMTD', 'ΔK', 'Log-mean temperature difference')],
      INCROPERA + ', ch. 11', 'F = 1 for pure counter- or co-current flow; from charts for multipass.',
      'A', {'Qd': (487.67, 'kW'), 'U': (850, 'W/(m2*K)'), 'F': (0.95, '1'), 'LMTD': (39.98, 'Δ°C')}, 'm2',
      lambda i: i['Qd'] * 1000 / (i['U'] * i['F'] * i['LMTD'])),
    E('heat.effectiveness_ntu', 'Effectiveness–NTU, counterflow', 'Exchangers',
      'eps = (1 - exp(-NTU * (1 - Cr))) / (1 - Cr * exp(-NTU * (1 - Cr)))',
      [V('eps', '1', 'Effectiveness', 0.5), V('NTU', '1', 'Number of transfer units'),
       V('Cr', '1', 'Capacity ratio Cmin/Cmax', 0.5)],
      INCROPERA + ', ch. 11', 'Counterflow, 0 ≤ Cr < 1. For Cr = 1 use eps = NTU/(1 + NTU).',
      'eps', {'NTU': (2.5, '1'), 'Cr': (0.6, '1')}, '1',
      eff_ntu_ref),
    E('heat.nusselt', 'Nusselt number', 'Convection',
      'Nu = h * L / k',
      [V('Nu', '1', 'Nusselt number'), V('h', 'W/(m2*K)', 'Film coefficient'),
       V('L', 'm', 'Characteristic length'), V('k', 'W/(m*K)', 'Fluid conductivity')],
      INCROPERA + ', ch. 6', 'L is the pipe diameter for internal flow.',
      'h', {'Nu': (320, '1'), 'L': (25, 'mm'), 'k': (0.62, 'W/(m*K)')}, 'W/(m2*K)',
      lambda i: i['Nu'] * i['k'] / (i['L'] / 1000)),
    E('heat.dittus_boelter', 'Dittus–Boelter (heating)', 'Convection',
      'Nu = 0.023 * Re^0.8 * Pr^0.4',
      [V('Nu', '1', 'Nusselt number'), V('Re', '1', 'Reynolds number'), V('Pr', '1', 'Prandtl number')],
      INCROPERA + ', ch. 8', 'Fluid being heated; Re > 10000, 0.6 < Pr < 160, L/D > 10. Use Pr^0.3 for cooling.',
      'Nu', {'Re': (5e4, '1'), 'Pr': (5.4, '1')}, '1',
      lambda i: 0.023 * i['Re'] ** 0.8 * i['Pr'] ** 0.4),
    E('heat.antoine', 'Antoine vapour pressure (mmHg, °C)', 'Vapour–liquid equilibrium',
      'log10(inUnit(P, "mmHg")) = A - B / (C + inUnit(T, "°C"))',
      [V('P', 'mmHg', 'Vapour pressure'), V('A', '1', 'Antoine A'), V('B', '1', 'Antoine B'),
       V('C', '1', 'Antoine C'), V('T', '°C', 'Temperature', 50)],
      FELDER_B, 'Constants are fitted for mmHg and °C over a stated range; do not extrapolate.',
      'P', {'A': (8.07131, '1'), 'B': (1730.63, '1'), 'C': (233.426, '1'), 'T': (100, '°C')}, 'mmHg',
      lambda i: 10 ** (i['A'] - i['B'] / (i['C'] + i['T']))),
    E('heat.clausius_clapeyron', 'Clausius–Clapeyron', 'Vapour–liquid equilibrium',
      'ln(P2 / P1) = -dHv / R * (1 / T2 - 1 / T1)',
      [V('P2', 'kPa', 'Vapour pressure at T2'), V('P1', 'kPa', 'Vapour pressure at T1'),
       V('dHv', 'J/mol', 'Enthalpy of vaporisation'), V('T2', 'K', 'Temperature 2'), V('T1', 'K', 'Temperature 1')],
      SVNA + ', Clapeyron equation', 'dHv constant over the range; vapour ideal; liquid volume negligible.',
      'P2', {'P1': (101.325, 'kPa'), 'dHv': (40.65, 'kJ/mol'), 'T2': (80, '°C'), 'T1': (100, '°C')}, 'kPa',
      lambda i: i['P1'] * math.exp(-i['dHv'] * 1000 / R * (1 / (i['T2'] + 273.15) - 1 / (i['T1'] + 273.15)))),
    E('heat.raoult', "Raoult's law (partial pressure)", 'Vapour–liquid equilibrium',
      'p = x * Psat',
      [V('p', 'kPa', 'Partial pressure'), V('x', '1', 'Liquid mole fraction', 0.5),
       V('Psat', 'kPa', 'Pure-component vapour pressure')],
      SVNA + ', vapour/liquid equilibrium', 'Ideal liquid solution, low pressure.',
      'p', {'x': (0.4, '1'), 'Psat': (180.4, 'kPa')}, 'kPa',
      lambda i: i['x'] * i['Psat']),
    E('heat.henry', "Henry's law", 'Vapour–liquid equilibrium',
      'p = H * x',
      [V('p', 'Pa', 'Partial pressure of solute'), V('H', 'Pa', 'Henry constant (mole-fraction basis)'),
       V('x', '1', 'Mole fraction of dissolved gas', 1e-5)],
      SVNA + ', vapour/liquid equilibrium', 'Dilute solute; H depends strongly on temperature.',
      'x', {'p': (0.21, 'atm'), 'H': (4.26e9, 'Pa')}, '1',
      lambda i: i['p'] * 101325 / i['H']),
    E('heat.relative_volatility', 'Relative volatility', 'Vapour–liquid equilibrium',
      'alpha = (y1 / x1) / (y2 / x2)',
      [V('alpha', '1', 'Relative volatility'), V('y1', '1', 'Vapour fraction of 1', 0.5),
       V('x1', '1', 'Liquid fraction of 1', 0.5), V('y2', '1', 'Vapour fraction of 2', 0.5), V('x2', '1', 'Liquid fraction of 2', 0.5)],
      MSH + ', ch. 21', 'Component 1 is the more volatile; binary: y2 = 1 − y1, x2 = 1 − x1.',
      'alpha', {'y1': (0.62, '1'), 'x1': (0.40, '1'), 'y2': (0.38, '1'), 'x2': (0.60, '1')}, '1',
      lambda i: (i['y1'] / i['x1']) / (i['y2'] / i['x2'])),
    E('heat.flash_binary', 'Isothermal flash, binary (Rachford–Rice)', 'Vapour–liquid equilibrium',
      'z1 * (K1 - 1) / (1 + Vf * (K1 - 1)) + (1 - z1) * (K2 - 1) / (1 + Vf * (K2 - 1)) = 0',
      [V('Vf', '1', 'Vapour fraction V/F', 0.5), V('z1', '1', 'Feed mole fraction of 1', 0.5),
       V('K1', '1', 'K-value of 1'), V('K2', '1', 'K-value of 2')],
      SVNA + ', vapour/liquid equilibrium', 'Two components; K-values at flash T and P; requires K1 > 1 > K2 for a two-phase result.',
      'Vf', {'z1': (0.45, '1'), 'K1': (2.2, '1'), 'K2': (0.55, '1')}, '1',
      flash_ref, rel_tol=1e-8),
]


REACTORS = [
    E('rxn.conversion', 'Conversion', 'Reaction progress',
      'X = (n0 - n) / n0',
      [V('X', '1', 'Fractional conversion', 0.5), V('n0', 'mol', 'Initial or fed amount of A'),
       V('n', 'mol', 'Remaining amount of A')],
      FOGLER + ', ch. 2', 'Based on the limiting reactant A.',
      'X', {'n0': (10, 'mol'), 'n': (2.5, 'mol')}, '1',
      lambda i: (i['n0'] - i['n']) / i['n0']),
    E('rxn.arrhenius', 'Arrhenius rate constant', 'Kinetics',
      'k = A * exp(-Ea / (R * T))',
      [V('k', 's^-1', 'Rate constant'), V('A', 's^-1', 'Pre-exponential factor'),
       V('Ea', 'J/mol', 'Activation energy'), V('T', 'K', 'Temperature')],
      FOGLER + ', ch. 3', 'Units of k and A match the reaction order (first order shown).',
      'k', {'A': (1.2e10, 's^-1'), 'Ea': (75, 'kJ/mol'), 'T': (80, '°C')}, 's^-1',
      lambda i: i['A'] * math.exp(-i['Ea'] * 1000 / (R * (i['T'] + 273.15)))),
    E('rxn.arrhenius_two_t', 'Rate constant at another temperature', 'Kinetics',
      'ln(k2 / k1) = -Ea / R * (1 / T2 - 1 / T1)',
      [V('k2', 's^-1', 'Rate constant at T2'), V('k1', 's^-1', 'Rate constant at T1'),
       V('Ea', 'J/mol', 'Activation energy'), V('T2', 'K', 'Temperature 2'), V('T1', 'K', 'Temperature 1')],
      FOGLER + ', ch. 3', 'Same reaction and order; Ea constant over the range.',
      'Ea', {'k2': (0.0122, 's^-1'), 'k1': (0.0019, 's^-1'), 'T2': (90, '°C'), 'T1': (70, '°C')}, 'kJ/mol',
      lambda i: -R * math.log(i['k2'] / i['k1']) / (1 / (i['T2'] + 273.15) - 1 / (i['T1'] + 273.15)) / 1000),
    E('rxn.space_time', 'Space time', 'Reactor design',
      'tau = V / v0',
      [V('tau', 's', 'Space time'), V('V', 'm3', 'Reactor volume'), V('v0', 'm3/s', 'Entering volumetric flow')],
      FOGLER + ', ch. 2', 'Equals mean residence time only for constant-density flow.',
      'tau', {'V': (5, 'm3'), 'v0': (12, 'm3/h')}, 'min',
      lambda i: i['V'] / (i['v0'] / 3600) / 60),
    E('rxn.cstr_first_order', 'CSTR volume, first order', 'Reactor design',
      'V = v0 * X / (k * (1 - X))',
      [V('V', 'm3', 'Reactor volume'), V('v0', 'm3/s', 'Volumetric flow'), V('X', '1', 'Conversion', 0.5),
       V('k', 's^-1', 'First-order rate constant')],
      FOGLER + ', ch. 5', 'Liquid phase (constant density), isothermal, irreversible first order.',
      'V', {'v0': (10, 'L/min'), 'X': (0.8, '1'), 'k': (0.0122, 's^-1')}, 'L',
      lambda i: (i['v0'] / 1000 / 60) * i['X'] / (i['k'] * (1 - i['X'])) * 1000),
    E('rxn.pfr_first_order', 'PFR volume, first order', 'Reactor design',
      'V = -(v0 / k) * ln(1 - X)',
      [V('V', 'm3', 'Reactor volume'), V('v0', 'm3/s', 'Volumetric flow'), V('k', 's^-1', 'First-order rate constant'),
       V('X', '1', 'Conversion', 0.5)],
      FOGLER + ', ch. 5', 'Constant density, isothermal, irreversible first order, plug flow.',
      'V', {'v0': (10, 'L/min'), 'k': (0.0122, 's^-1'), 'X': (0.8, '1')}, 'L',
      lambda i: -(i['v0'] / 1000 / 60 / i['k']) * math.log(1 - i['X']) * 1000),
    E('rxn.batch_first_order', 'Batch time, first order', 'Reactor design',
      't = -ln(1 - X) / k',
      [V('t', 's', 'Reaction time'), V('X', '1', 'Conversion', 0.5), V('k', 's^-1', 'First-order rate constant')],
      FOGLER + ', ch. 5', 'Constant volume, isothermal, irreversible first order.',
      't', {'X': (0.9, '1'), 'k': (0.0019, 's^-1')}, 'min',
      lambda i: -math.log(1 - i['X']) / i['k'] / 60),
    E('rxn.batch_second_order', 'Batch time, second order', 'Reactor design',
      't = X / (k * CA0 * (1 - X))',
      [V('t', 's', 'Reaction time'), V('X', '1', 'Conversion', 0.5), V('k', 'm3/(mol*s)', 'Second-order rate constant'),
       V('CA0', 'mol/m3', 'Initial concentration of A')],
      FOGLER + ', ch. 5', 'Constant volume, isothermal, rate = k·CA² (A + A or equimolar A + B).',
      't', {'X': (0.9, '1'), 'k': (0.5, 'L/(mol*min)'), 'CA0': (2, 'mol/L')}, 'min',
      lambda i: i['X'] / (i['k'] * i['CA0'] * (1 - i['X']))),
    E('rxn.selectivity', 'Instantaneous selectivity', 'Reaction progress',
      'S = rD / rU',
      [V('S', '1', 'Selectivity D/U'), V('rD', 'mol/(m3*s)', 'Rate of formation of desired product'),
       V('rU', 'mol/(m3*s)', 'Rate of formation of undesired product')],
      FOGLER + ', ch. 8', 'Both rates at the same point and conditions.',
      'S', {'rD': (0.84, 'mol/(m3*s)'), 'rU': (0.21, 'mol/(m3*s)')}, '1',
      lambda i: i['rD'] / i['rU']),
    E('rxn.mixing_balance', 'Mixing: component balance', 'Balances',
      'x3 = (m1 * x1 + m2 * x2) / (m1 + m2)',
      [V('x3', '1', 'Mixed mass fraction', 0.5), V('m1', 'kg/s', 'Stream 1 mass flow'), V('x1', '1', 'Stream 1 fraction', 0.5),
       V('m2', 'kg/s', 'Stream 2 mass flow'), V('x2', '1', 'Stream 2 fraction', 0.5)],
      FELDER + ', ch. 4', 'Steady state, no reaction, two inlets and one outlet.',
      'x3', {'m1': (1200, 'kg/h'), 'x1': (0.35, '1'), 'm2': (800, 'kg/h'), 'x2': (0.05, '1')}, '1',
      lambda i: (i['m1'] * i['x1'] + i['m2'] * i['x2']) / (i['m1'] + i['m2'])),
    E('rxn.mixing_temperature', 'Mixing: outlet temperature', 'Balances',
      'T3 = (m1 * T1 + m2 * T2) / (m1 + m2)',
      [V('T3', 'K', 'Mixed temperature'), V('m1', 'kg/s', 'Stream 1 mass flow'), V('T1', 'K', 'Stream 1 temperature'),
       V('m2', 'kg/s', 'Stream 2 mass flow'), V('T2', 'K', 'Stream 2 temperature')],
      FELDER + ', ch. 8', 'Steady state, adiabatic, same constant cp for both streams, no phase change.',
      'T3', {'m1': (1200, 'kg/h'), 'T1': (80, '°C'), 'm2': (800, 'kg/h'), 'T2': (20, '°C')}, '°C',
      lambda i: (i['m1'] * (i['T1'] + 273.15) + i['m2'] * (i['T2'] + 273.15)) / (i['m1'] + i['m2']) - 273.15),
    E('rxn.fenske', 'Fenske minimum stages', 'Distillation',
      'Nmin = ln((xD / (1 - xD)) * ((1 - xB) / xB)) / ln(alpha)',
      [V('Nmin', '1', 'Minimum number of theoretical stages'), V('xD', '1', 'Light key in distillate', 0.5),
       V('xB', '1', 'Light key in bottoms', 0.5), V('alpha', '1', 'Relative volatility')],
      MSH + ', ch. 21', 'Total reflux, constant relative volatility; includes the reboiler as a stage.',
      'Nmin', {'xD': (0.95, '1'), 'xB': (0.05, '1'), 'alpha': (2.45, '1')}, '1',
      lambda i: math.log((i['xD'] / (1 - i['xD'])) * ((1 - i['xB']) / i['xB'])) / math.log(i['alpha'])),
    E('rxn.underwood_binary', 'Minimum reflux, binary (saturated-liquid feed)', 'Distillation',
      'Rmin = (xD / xF - alpha * (1 - xD) / (1 - xF)) / (alpha - 1)',
      [V('Rmin', '1', 'Minimum reflux ratio'), V('xD', '1', 'Light key in distillate', 0.5),
       V('xF', '1', 'Light key in feed', 0.5), V('alpha', '1', 'Relative volatility')],
      MSH + ', ch. 21', 'Binary, constant alpha, saturated-liquid feed (q = 1).',
      'Rmin', {'xD': (0.95, '1'), 'xF': (0.40, '1'), 'alpha': (2.45, '1')}, '1',
      lambda i: (i['xD'] / i['xF'] - i['alpha'] * (1 - i['xD']) / (1 - i['xF'])) / (i['alpha'] - 1)),
]

PACKS = [
    ('stoichiometry', 'Stoichiometry & solutions', STOICHIOMETRY),
    ('fluids', 'Fluids & transport', FLUIDS),
    ('heat', 'Heat, mass transfer & thermo', HEAT),
    ('reactors', 'Reactors & unit operations', REACTORS),
]

if __name__ == '__main__':
    ids = set()
    for key, title, entries in PACKS:
        print(f'== {title} ({len(entries)})')
        for e in entries:
            assert e['id'] not in ids, e['id']
            ids.add(e['id'])
            ex = e['example']
            vals = {k: v for k, (v, _u) in ex['inputs'].items()}
            print(f"  {e['id']:32s} {ex['unknown']:6s} = {ex['reference'](vals):.10g} {ex['unit']}")
    print('total', len(ids))
