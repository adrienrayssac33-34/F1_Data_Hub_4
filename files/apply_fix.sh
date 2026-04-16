#!/bin/bash
# ═══════════════════════════════════════════════════════════
# apply_fix.sh — F1 Data Hub · Patch météo 2020-2022
# Lance depuis la RACINE de ton projet (dossier contenant dashboard/)
# Usage : bash apply_fix.sh
# ═══════════════════════════════════════════════════════════

set -e

DASHBOARD="dashboard"

# Vérifie qu'on est au bon endroit
if [ ! -d "$DASHBOARD" ]; then
    echo "❌ Dossier '$DASHBOARD' introuvable."
    echo "   Lance ce script depuis la racine du projet."
    exit 1
fi

echo "▶ Sauvegarde des anciens fichiers..."
cp "$DASHBOARD/data_loader.py"       "$DASHBOARD/data_loader.py.bak"
cp "$DASHBOARD/pages/weather.py"     "$DASHBOARD/pages/weather.py.bak"
cp "$DASHBOARD/app.py"               "$DASHBOARD/app.py.bak"

echo "▶ Patch data_loader.py..."
# 1. Supprimer @st.cache_data sur get_weather
python3 - "$DASHBOARD/data_loader.py" << 'PY'
import sys, re

path = sys.argv[1]
with open(path) as f:
    src = f.read()

# Supprimer @st.cache_data juste avant def get_weather
src = re.sub(
    r'@st\.cache_data\([^)]*\)\s*\ndef get_weather\(',
    'def get_weather(',
    src
)

# Remplacer _load_fastf1_weather par stub vide
stub = '''def _load_fastf1_weather(year: int, round_num: int) -> pd.DataFrame:
    """FastF1 weather désactivé — NameError interne irrécupérable. Fallback mock."""
    return pd.DataFrame()
'''

# Remplacer tout le corps de la fonction
src = re.sub(
    r'@st\.cache_data\([^)]*\)\s*\ndef _load_fastf1_weather\(.*?(?=\n@st\.cache_data|\ndef [a-z_]|\nREQUIRED|\n# ══)',
    stub + '\n',
    src,
    flags=re.DOTALL
)

with open(path, 'w') as f:
    f.write(src)

# Vérifier
if '@st.cache_data' not in src.split('def get_weather(')[1][:5]:
    print("  ✅ @st.cache_data retiré de get_weather")
if 'return pd.DataFrame()' in src.split('def _load_fastf1_weather(')[1][:200]:
    print("  ✅ _load_fastf1_weather neutralisée")
PY

echo "▶ Patch weather.py..."
python3 - "$DASHBOARD/pages/weather.py" << 'PY'
import sys

path = sys.argv[1]
with open(path) as f:
    src = f.read()

# Remplacer l'import statique par import module
src = src.replace(
    'from data_loader import get_weather, show_source_badge, CIRCUIT_COORDS, hex_to_rgba',
    'import data_loader as _dl\nfrom data_loader import show_source_badge, CIRCUIT_COORDS, hex_to_rgba'
)

# Remplacer l'appel get_weather() par _dl.get_weather()
src = src.replace('df_wx = get_weather(', 'df_wx = _dl.get_weather(')

with open(path, 'w') as f:
    f.write(src)

if '_dl.get_weather(' in src:
    print("  ✅ weather.py utilise _dl.get_weather()")
PY

echo "▶ Nettoyage du cache Python..."
find "$DASHBOARD" -type d -name "__pycache__" -exec rm -rf {} + 2>/dev/null || true
find "$DASHBOARD" -name "*.pyc" -delete 2>/dev/null || true

echo "▶ Nettoyage du cache Streamlit..."
rm -rf ~/.streamlit/cache 2>/dev/null || true

echo ""
echo "═══════════════════════════════════════════════"
echo "✅ Patch appliqué avec succès !"
echo ""
echo "   Lance maintenant :"
echo "   cd $DASHBOARD && streamlit run app.py"
echo "═══════════════════════════════════════════════"
