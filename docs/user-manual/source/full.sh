#!/bin/bash
# Captures every screenshot used in the user manual, from a clean app state.

D=python\ drive.py
d() { python drive.py "$@" | grep -v '^saved' || true; }
rm -f shots/*.png
d reset
d shot 01_home_empty
d tap Catalogue;            d shot 02_catalogue
d tap Fluids;               d shot 03_fluids
d tap "Reynolds number";    d shot 04_entry
d tap "Add to my formulas"; sleep 1; d shot 05_added
d back; d back; d back;     sleep 1; d shot 06_home_list
d tap "Reynolds number";    d shot 07_calc_empty
d field "Density" 998
d field "Mean velocity" 2
d field "Diameter" 50
d field "Dynamic viscosity" 1.002
d hide
d tapexact m;   d tapexact mm      # D: m -> mm
d tapexact "Pa*s"; d tapexact cP   # mu: Pa*s -> cP
sleep 1; d shot 08_calc_result
# continue from 08 (calculator with result on screen)
d tapexact "±" 1
d field "Standard uncertainty" 0.02
d hide; sleep 1; d shot 09_uncertainty
d tap "Save to history"; sleep 0.5; d shot 10_saved
sleep 4
d tapexact D
d field "Reynolds number" 99600.8
d hide; sleep 1; d shot 11_solve_for
d back; sleep 1
d tap "New formula"
d field "Name" "Sulfuric acid mass"
d field "Formula" 'm = n * MW("H2SO4")'
d hide; sleep 1; d shot 12_editor_error
d fieldn "Unit" 0 g
d fieldn "Unit" 1 mol
d hide; sleep 1; d shot 13_editor_ready
d tap Save; sleep 2; d shot 14_home_two
d tap "Sulfuric acid mass"
d field "n" 0.5
d hide; sleep 1; d shot 15_mw_result
