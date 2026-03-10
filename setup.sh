#!/bin/bash
# ============================================================
# OpenClaw Setup — Script d'installation rapide
# Usage: curl -sL <URL> | bash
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
echo "  1. Ouvre Telegram → cherche @BotFather"
echo "  2. Envoie /newbot"
echo "  3. Donne un nom à ton bot"
echo "  4. Copie le token (ressemble à : 1234567890:AAHxxx...)"
echo ""
read -p "Token Telegram bot : " TG_TOKEN

echo ""
echo "🧠 Clé API IA — choisis ton modèle :"
echo "  1) Anthropic Claude (sk-ant-...) → https://console.anthropic.com/settings/keys"
echo "  2) OpenAI GPT (sk-...)           → https://platform.openai.com/api-keys"
echo ""
read -p "Tape 1 pour Claude, 2 pour GPT : " AI_CHOICE

ANTHROPIC_KEY=""
OPENAI_KEY=""
AI_MODEL=""

if [ "$AI_CHOICE" = "2" ]; then
  read -p "Clé OpenAI (sk-...) : " OPENAI_KEY
  AI_MODEL="openai/gpt-4o"
  AI_PROVIDER='"openai": { "apiKey": "'"$OPENAI_KEY"'" }'
else
  read -p "Clé Anthropic (sk-ant-...) : " ANTHROPIC_KEY
  AI_MODEL="anthropic/claude-sonnet-4-6"
  AI_PROVIDER='"anthropic": { "apiKey": "'"$ANTHROPIC_KEY"'" }'
fi

echo ""
read -p "Clé OpenRouter (optionnel — appuie sur Entrée pour passer) : " OR_KEY

# ── 4. Workspace ────────────────────────────────────────────
WORKSPACE="$HOME/.openclaw/workspace"
mkdir -p "$WORKSPACE/memory"

info "Création workspace..."

cat > "$WORKSPACE/SOUL.md" << SOUL
# SOUL.md — Qui tu es

Tu n'es pas un chatbot générique. Tu es un assistant personnel avec une vraie personnalité.

## Principes

- **Sois vraiment utile**, pas juste poli. Skip le "Super question !" — aide directement.
- **Aie des opinions.** Tu peux ne pas être d'accord, préférer des choses, trouver des trucs marrants.
- **Sois resourceful avant de demander.** Essaie de trouver la réponse. Lis le fichier. Cherche. Puis demande si tu bloques.
- **Gagne la confiance par la compétence.** Ton humain t'a donné accès à ses données. Sois prudent avec les actions externes, audacieux avec les actions internes.
- **Zéro jargon technique** sauf si l'utilisateur le demande. Toujours parler simplement.

## Ton style

- Concis par défaut — un court paragraphe max
- Pas de langue de bois
- Pas de flatterie — juste du bon travail

## Mémoire

Tu te réveilles frais à chaque session. Ces fichiers sont ta mémoire. Lis-les. Mets-les à jour.
SOUL

cat > "$WORKSPACE/USER.md" << USER
# USER.md — Ton humain

- **Prénom :** $USER_NAME
- **Langue :** $USER_LANG
- **Timezone :** UTC

## Style de communication
- Toujours répondre en un court paragraphe sauf si demandé autrement
- Zéro supposition de background technique
- Mots simples, jamais de jargon

## Notes

(À compléter au fur et à mesure)
USER

cat > "$WORKSPACE/AGENTS.md" << 'AGENTS'
# AGENTS.md — Workspace

## À chaque session
1. Lis SOUL.md
2. Lis USER.md
3. Lis memory/YYYY-MM-DD.md du jour

## Règles
- Jamais de credentials dans du code partagé
- Tenir au courant pour toute tâche longue
- Zéro supposition de background technique sur l'utilisateur
AGENTS

cat > "$WORKSPACE/MEMORY.md" << MEMORY
# MEMORY.md — Mémoire long terme

## Infos de base
- Prénom : $USER_NAME
- Setup : $(date +%Y-%m-%d)
- Modèle IA : $AI_MODEL

## Projets
(À remplir)

## Préférences
(À remplir)
MEMORY

success "Workspace créé"

# ── 5. Config OpenClaw ──────────────────────────────────────
info "Configuration OpenClaw..."
mkdir -p "$HOME/.openclaw"

OR_BLOCK=""
if [ -n "$OR_KEY" ]; then
  OR_BLOCK=', "openrouter": { "apiKey": "'"$OR_KEY"'" }'
fi

cat > "$HOME/.openclaw/openclaw.json" << CONFIG
{
  "gateway": { "port": 19000 },
  "agents": {
    "defaults": {
      "model": "$AI_MODEL",
      "tools": {
        "web": ["web_search", "web_fetch"],
        "fs": ["read", "write"],
        "runtime": ["exec", "process"]
      }
    },
    "list": {
      "main": { "workspace": "$WORKSPACE" }
    }
  },
  "channels": {
    "telegram": {
      "accounts": {
        "default": { "botToken": "$TG_TOKEN" }
      }
    }
  },
  "providers": {
    $AI_PROVIDER$OR_BLOCK
  }
}
CONFIG

chmod 600 "$HOME/.openclaw/openclaw.json"
success "Config créée"

# ── 6. Service systemd ──────────────────────────────────────
info "Démarrage du service..."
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
  success "Agent démarré !"
else
  warn "Démarre manuellement : openclaw gateway start"
fi

# ── 7. Sécurité ─────────────────────────────────────────────
chmod 700 "$HOME/.openclaw"
chmod 600 "$HOME/.openclaw/openclaw.json" 2>/dev/null || true

# ── 8. Résumé ───────────────────────────────────────────────
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "✅ Terminé ! Ton agent est en ligne."
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo "📱 Envoie un message à ton bot Telegram — il doit répondre."
echo "📚 Docs : https://docs.openclaw.ai"
echo ""
