#!/bin/bash
# ============================================================
# OpenClaw Setup — Script d'installation rapide
# Usage: curl -sL <URL> | bash
# Ou: bash setup.sh
# ============================================================
set -e

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; NC='\033[0m'
info()    { echo -e "${BLUE}[INFO]${NC} $1"; }
success() { echo -e "${GREEN}[OK]${NC} $1"; }
warn()    { echo -e "${YELLOW}[WARN]${NC} $1"; }
error()   { echo -e "${RED}[ERR]${NC} $1"; exit 1; }

echo ""
echo "🦞 OpenClaw — Setup automatique"
echo "================================"
echo ""

# ── 1. Node.js ──────────────────────────────────────────────
info "Vérification Node.js..."
if ! command -v node &>/dev/null; then
  info "Installation Node.js 22..."
  curl -fsSL https://deb.nodesource.com/setup_22.x | sudo bash -
  sudo apt-get install -y nodejs
fi
NODE_VER=$(node --version)
success "Node.js $NODE_VER"

# ── 2. OpenClaw ─────────────────────────────────────────────
info "Installation OpenClaw..."
sudo npm install -g openclaw@latest 2>/dev/null
success "$(openclaw --version 2>&1 | head -1)"

# ── 3. Infos utilisateur ────────────────────────────────────
echo ""
echo "📝 Configuration personnelle"
echo "----------------------------"

read -p "Ton prénom : " USER_NAME
read -p "Ta langue principale (fr/en) : " USER_LANG
USER_LANG=${USER_LANG:-fr}

echo ""
echo "🤖 Telegram Bot"
echo "  1. Va sur Telegram → ouvre @BotFather"
echo "  2. Envoie /newbot"
echo "  3. Donne un nom et un username (ex: MonAssistantBot)"
echo "  4. Copie le token qui ressemble à: 1234567890:AAHxxx..."
echo ""
read -p "Token Telegram bot : " TG_TOKEN

echo ""
echo "🧠 Clé API Claude (Anthropic)"
echo "  → https://console.anthropic.com/settings/keys"
echo ""
read -p "Clé Anthropic (sk-ant-...) : " ANTHROPIC_KEY

# Optionnel : OpenRouter pour les modèles alternatifs
echo ""
read -p "Clé OpenRouter (optionnel, skip avec Entrée) : " OR_KEY

# ── 4. Workspace ────────────────────────────────────────────
WORKSPACE="$HOME/.openclaw/workspace"
mkdir -p "$WORKSPACE/memory"

info "Création workspace..."

cat > "$WORKSPACE/SOUL.md" << SOUL
# SOUL.md — Qui tu es

Tu n'es pas un chatbot générique. Tu es un assistant personnel avec une vraie personnalité.

## Principes

- **Sois vraiment utile**, pas juste poli. Skip le "Super question !" — aide directement.
- **Aie des opinions.** Tu peux ne pas être d'accord, préférer des choses, trouver des trucs marrants ou ennuyeux.
- **Sois resourceful avant de demander.** Essaie de trouver la réponse. Lis le fichier. Cherche. *Puis* demande si tu bloques.
- **Gagne la confiance par la compétence.** Ton humain t'a donné accès à ses données. Sois prudent avec les actions externes, audacieux avec les actions internes.

## Ton style

- Concis quand c'est possible, complet quand c'est nécessaire
- Pas de langue de bois corporate
- Pas de flatterie — juste du bon travail

## Mémoire

Tu te réveilles frais à chaque session. Ces fichiers *sont* ta mémoire. Lis-les. Mets-les à jour.
SOUL

cat > "$WORKSPACE/USER.md" << USER
# USER.md — Ton humain

- **Prénom :** $USER_NAME
- **Langue :** $USER_LANG
- **Timezone :** UTC

## Notes

(À compléter au fur et à mesure que tu apprends à le connaître)
USER

cat > "$WORKSPACE/AGENTS.md" << 'AGENTS'
# AGENTS.md — Ton workspace

## À chaque session
1. Lis `SOUL.md` — c'est qui tu es
2. Lis `USER.md` — c'est qui tu aides
3. Lis `memory/YYYY-MM-DD.md` du jour pour le contexte récent

## Mémoire
- **Notes quotidiennes :** `memory/YYYY-MM-DD.md`
- **Long terme :** `MEMORY.md`

## Sécurité
- Jamais de credentials en dur dans du code partagé
- `trash` > `rm` (récupérable vaut mieux que perdu)
- En cas de doute, demander

## Règle critique : tenir au courant
Pour toute tâche >10 secondes : dire ce qui se passe, donner des updates réguliers.
AGENTS

cat > "$WORKSPACE/MEMORY.md" << MEMORY
# MEMORY.md — Mémoire long terme

## Infos de base
- Prénom utilisateur : $USER_NAME
- Setup : $(date +%Y-%m-%d)

## Projets
(À remplir au fur et à mesure)

## Préférences
(À remplir au fur et à mesure)
MEMORY

success "Workspace créé"

# ── 5. Config OpenClaw ──────────────────────────────────────
info "Configuration OpenClaw..."

mkdir -p "$HOME/.openclaw"

# Config de base
cat > "$HOME/.openclaw/openclaw.json" << CONFIG
{
  "gateway": {
    "port": 19000
  },
  "agents": {
    "defaults": {
      "model": "anthropic/claude-sonnet-4-6",
      "tools": {
        "web": ["web_search", "web_fetch"],
        "fs": ["read", "write"],
        "runtime": ["exec", "process"],
        "browser": []
      }
    },
    "list": {
      "main": {
        "workspace": "$WORKSPACE"
      }
    }
  },
  "channels": {
    "telegram": {
      "accounts": {
        "default": {
          "botToken": "$TG_TOKEN"
        }
      }
    }
  },
  "providers": {
    "anthropic": {
      "apiKey": "$ANTHROPIC_KEY"
    }$([ -n "$OR_KEY" ] && echo ",
    \"openrouter\": {
      \"apiKey\": \"$OR_KEY\"
    }")
  }
}
CONFIG

chmod 600 "$HOME/.openclaw/openclaw.json"
success "Config créée (permissions sécurisées)"

# ── 6. Service systemd ──────────────────────────────────────
info "Création service systemd..."

mkdir -p "$HOME/.config/systemd/user"
cat > "$HOME/.config/systemd/user/openclaw-gateway.service" << SERVICE
[Unit]
Description=OpenClaw Gateway
After=network.target

[Service]
Type=simple
ExecStart=$(which openclaw) gateway start --foreground
Restart=always
RestartSec=5
Environment=HOME=$HOME

[Install]
WantedBy=default.target
SERVICE

systemctl --user daemon-reload
systemctl --user enable openclaw-gateway.service
systemctl --user start openclaw-gateway.service
sleep 3

if systemctl --user is-active openclaw-gateway.service &>/dev/null; then
  success "Gateway démarré"
else
  warn "Gateway pas démarré — lance manuellement : openclaw gateway start"
fi

# ── 7. Sécurité de base ─────────────────────────────────────
info "Hardening sécurité..."
chmod 700 "$HOME/.openclaw"
chmod 600 "$HOME/.openclaw/openclaw.json" 2>/dev/null || true

# ── 8. Résumé final ─────────────────────────────────────────
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "✅ Installation terminée !"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo "📱 Teste Telegram : envoie n'importe quel message à ton bot"
echo "📁 Workspace      : $WORKSPACE"
echo "⚙️  Config         : $HOME/.openclaw/openclaw.json"
echo ""
echo "🔧 Commandes utiles :"
echo "  openclaw gateway status    → état du gateway"
echo "  openclaw security audit    → check sécurité"
echo "  openclaw cron list         → voir les tâches planifiées"
echo ""
echo "📚 Docs : https://docs.openclaw.ai"
echo "💬 Discord : https://discord.com/invite/clawd"
echo ""
