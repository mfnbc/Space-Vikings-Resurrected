# data/stars.json: the real stars within 20 light-years

Made by `tools/make_star_chart.py`, read by `scripts/core/star_chart.gd`, held by `tests/check_star_chart.gd`, measured by `tests/star_run.gd`.
80 systems, sources fetched on 23 December 2026. The radius is `LIMIT` in the script.

## A system

One line each, nearest first, the Sun first of all.

- `name`: the proper name of a star brighter than magnitude 3, else Bayer or Flamsteed, else a proper or well-known catalogue name, else the
  Gliese number (above GJ 10000 the numbers are CNS5's own), else CNS5's. Some are set by hand, `COMMON` in the script. `also`: other proper names in the system.
- `at`: light-years from the Sun, equatorial J2000 (ICRS): x to right ascension 0h, y to 6h, z to the north celestial pole. Godot's y
  is up, so turn it when drawing. It is the place of the system's brightest star; a far companion, as Proxima (0.2 light-years off), has none of its own.
- `class`: of the brightest star, a key of `rates`: A F G K M L, D a white dwarf, `giant`. `type`: the catalogued spectral type, left out where
  none was found; the class is then read off the brightness.
- `stars`: components, brown dwarfs too, as CNS5 counts them, seven systems corrected by the RECONS list (`COMPONENTS` in the script).
- `planets`: confirmed planets. `zone`: those of them in the conservative habitable zone, of any size. `known`: those of them small enough to be a world.
- `draw`: a number from 0 to 1 fixed by `seed`. The system has a projected world if `draw` < `rates[class]` x `multiplier`. It is left out where
  `zone` is above 0: such a system has its known world or none.

## Rules

- **System**: components are merged if they share a Gliese number, if CNS5 names one as the other's primary, or if they are within 0.2
  light-years across the sky, 5 % in distance and 5 km/s in motion across it. The last joins none within 20 light-years.
- **Star**: brighter than absolute G 16.90, CNS5's own line to the brown dwarfs. 16 entries are left out: brown dwarfs, and CNS5 3707, which has the colour of a white dwarf but is
  fainter than that line, with an error of 2 milliarcseconds: taken for an error of measurement.
- **Confirmed**: listed by at least two of the three planet catalogues below (in OEC, under "Confirmed planets") and under 13 Jupiter masses. This
  leaves out some recent finds that only one of them has, so it can miss real planets.
- **Habitable zone**: Kopparapu et al. 2014 (arXiv:1404.5292), one Earth mass, from the runaway to the maximum greenhouse. The star's light and
  temperature are read off its absolute brightness by E. Mamajek's table of dwarfs (2022.04.16), so they are typical, not measured.
- **World**: such a planet of at most 3 Earth masses (a least mass, mostly), the size limit of the conservative sample of the Habitable Worlds Catalog (phl.upr.edu/hwc).
- **Earth** is put in by hand. Mars also lies in the zone by this rule, so `zone` is 2 for the Sun.

Known worlds: Earth, Alpha Centauri b (Proxima b), GJ 1061 d, Teegarden's Star c, GJ 1002 b and c, GJ 3323 c.
Just outside, by the wider zone (recent Venus to early Mars): Teegarden's Star b, Luyten's Star b, Wolf 1061 c, Tau Ceti e. In the zone but above 3 Earth
masses: Lacaille 9352 d, GJ 251 c, 82 Eridani d, GJ 229 c, Wolf 1055 b, GJ 687 b, GJ 876 b and c.

## How complete it is

Held against the RECONS list of the nearest stars (2012), system by system: every system there within 20 light-years is here, but for those that newer parallaxes
put farther off (GJ 1221, GJ 338, LP 944-20, GJ 300) and brown dwarfs. One is here that is not there, GJ 12259. Distances agree within 4 %.
CNS5 had two bad Hipparcos parallaxes of close pairs: GJ 1005 is put right, and GJ 661 falls outside, at 20.9. **Before widening the chart, look for others like them**:
stars whose `parallax_error` in CNS5 is over 3.

## Projected worlds

| class | rocky planets in the zone, a star | from |
|---|---|---|
| F G K | 0.37 (+0.48, -0.21) | Bryson et al. 2021, arXiv:2010.14812: 0.5 to 1.5 Earth radii, stars of 4800 to 6300 K; the lower of its two bounds, the upper is 0.60 (+0.90, -0.36) |
| M | 0.086 (+0.179, -0.082) | Bergsten et al. 2023, arXiv:2310.11613; Dressing & Charbonneau 2015, arXiv:1501.01623, had 0.16 (+0.17, -0.07) |
| A, L, white dwarfs, giants | 0 | no measured rate was found: "not known", not "none" |

`multiplier` is the one number for optimism, on all rates. 1.0, the default, is the published rates with every such planet habitable. Below 1 it is the share that are
habitable, which nobody has measured; above 1 the rates are higher than published. 0.3 gives few projected worlds (2), 1.0 middling (9), 3.0 many (20, and every F, G and K
star without a known planet in the zone has one).

**Very uncertain.** The rates are extrapolated from a handful of planets, and their own errors run from a twentieth to three times the value. They are stretched
here to hotter F and cooler K stars than were measured. Only the brightest star of a system counts, and close pairs, which have fewer planets, are not marked down.
**A habitable zone is not habitability**: it says only that water could be liquid under a suitable air. The same goes for the known worlds
other than Earth: known means a known planet in the zone.

## Sources and licences

Read on 23 December 2026 on the sources' own pages.

| source | used for | wording |
|---|---|---|
| Fifth Catalogue of Nearby Stars, continuously updated (Golovin et al. 2023, A&A 670, A19), https://dc.g-vo.org/tableinfo/cns5update.main | places, brightness, systems, planets | "CNS5 is licensed under the Creative Commons Attribution 4.0 License" |
| HYG 4.4, David Nash, https://codeberg.org/astronexus/hyg | names, spectral types | "This work is licensed under a Creative Commons Attribution-ShareAlike 4.0 International License" |
| Open Exoplanet Catalogue, https://github.com/OpenExoplanetCatalogue/open_exoplanet_catalogue | planets | "The database is licensed under an MIT license"; its notice is below |
| Celestia, extrasolar.ssc and .stc, Thomas W. Tarrants, https://github.com/CelestiaProject/CelestiaContent | planets | in the files: "SPDX-License-Identifier: CC-BY-4.0" |

- Because of HYG, **stars.json is CC BY-SA 4.0**: name the sources above, say it was changed, and pass on changed versions of this file under the same licence.
- **Doubt.** ESA gives Gaia's and Hipparcos' own data out under CC BY-NC 3.0 IGO and wants to be asked before commercial use
  (https://www.cosmos.esa.int/web/gaia-users/license). CNS5, HYG and Celestia are built on those measurements, and their makers give them out under the
  freer licences above. The chart relies on those. Whoever sells a game with it should settle this first (data.licences@esa.int). No ESA archive was used directly.
- Not used: Gaia and Hipparcos directly (non-commercial); the NASA Exoplanet Archive (no licence found on its pages, only how to credit it).
- Facts typed in: the parallaxes of Alpha Centauri (Akeson et al. 2021, arXiv:2104.10086; CNS5 gives the pair Proxima's) and GJ 1005 (Benedict et al. 2016, arXiv:1608.04775);
  Mamajek's table, in the script; and from http://www.recons.org/TOP100.posted.htm (2012), which carries no licence that was found, the parallax of GJ 661, seven counts of
  components, some names, and the test's distances.

Open Exoplanet Catalogue notice:

> Copyright (C) 2012 Hanno Rein
>
> Permission is hereby granted, free of charge, to any person obtaining a copy of this database and associated scripts (the "Database"), to deal in the Database
> without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Database, and
> to permit persons to whom the Database is furnished to do so, subject to the following conditions:
>
> The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Database. A reference to the Database shall
> be included in all scientific publications that make use of the Database.
>
> THE DATABASE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A
> PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION
> OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE DATABASE OR THE USE OR OTHER DEALINGS IN THE DATABASE.
