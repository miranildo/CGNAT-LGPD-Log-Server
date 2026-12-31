#!/bin/bash
# ======================================================================
# SCRIPT DE INSTALAÇÃO - SISTEMA LGPD IPv6 Only VERSÃO MIKROTIK 1.0
# ======================================================================
# Versão: 1.0 - Debian 13 x64 - 30/12/2026
# Autor: WEBLINE TELECOM - Sistema LGPD IPv6 Only  - João Pessoa/PB
# Router: RouterOs v7 - Mikrotik
# ======================================================================

set -e

# ============================================================
# BLOCO 0 — CABEÇALHO E CONFIGURAÇÕES INICIAIS
# ============================================================

# 0.3 Cores
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# 0.4 Funções auxiliares de saída
print_header() {
    echo ""
    echo "============================================================"
    echo -e "${GREEN}$1${NC}"
    echo "============================================================"
    echo ""
}

print_success() { echo -e "${GREEN}✅ $1${NC}"; }
print_error() { echo -e "${RED}❌ $1${NC}"; }
print_warning() { echo -e "${YELLOW}⚠️  $1${NC}"; }
print_info() { echo -e "${BLUE}ℹ️  $1${NC}"; }

check_root() {
    if [[ $EUID -ne 0 ]]; then
        print_error "Este script deve ser executado como root!"
        exit 1
    fi
}

# 0.5 Configurações
DB_PASS_CGNAT="Abc@00000000"
DB_PASS_SYNC="Abc@00000000"
MK_AUTH_IP="172.31.254.2"
MK_AUTH_USER="root"
MK_AUTH_PASS="000000000@Abcd"
MK_AUTH_DB_PASS="vertrigo"
MK_AUTH_DB_TABLE="mkradius"
MIKROTIK_IP="192.168.88.1"
MIKROTIK_USER="admin"
MIKROTIK_PASS="Abc00000"
MIKROTIK_PORT="22"
TIMEZONE="America/Recife"
SHM_SIZE="2G"
TEL_TOKEN="SEU_TOKEN_TELEGRAM"
TEL_CHAT_ID="SEU_ID_TELEGRAM"
TEL_ENVIO="SIM"
MAX_TENTATIVAS="3"

# ============================================================
# INÍCIO
# ============================================================

clear
print_header "🚀 INSTALADOR LGPD IPv6 Only RouterOs v7"
echo "📌 Versão 1.0"
echo ""
echo "Serão instalados:"
echo "  ✅ PostgreSQL 15 com banco de dados"
echo "  ✅ Python 3 com ambiente virtual"
echo "  ✅ Apache2 + PHP"
echo "  ✅ Interface web completa (TODAS AS PÁGINAS)"
echo "  ✅ Scripts de backup e monitoramento"
echo "  ✅ Integração com MK-AUTH (usando sis_cliente e sis_adicional)"
echo "  ✅ Sincronização IPv6 do Mikrotik v7"
echo "  ✅ Busca IPv6 independente (não depende de CGNAT)"
echo "  ✅ Monitoramento automático do /dev/shm"
echo ""
echo "🌐 Timezone configurado para: $TIMEZONE"
echo ""
read -p "Deseja continuar? (S/N): " -n 1 -r
echo
if [[ ! $REPLY =~ ^[Ss]$ ]]; then
    print_error "Instalação cancelada."
    exit 0
fi

# ============================================================
# BLOCO 1 — VERIFICANDO PERMISSÕES
# ============================================================
print_header "1. VERIFICANDO PERMISSÕES"
check_root
print_success "Usuário root verificado"

# ============================================================
# BLOCO 2 — TIMEZONE E NTP
# ============================================================
print_header "2. CONFIGURANDO TIMEZONE E NTP"

if ! command -v chronyc &> /dev/null; then
    print_info "Instalando chrony para sincronização de horário..."
    apt update
    apt install -y chrony
fi

print_info "Configurando chrony..."
systemctl enable chrony 2>/dev/null || true
systemctl start chrony 2>/dev/null || true
sleep 3

print_info "Configurando timezone para $TIMEZONE..."
timedatectl set-timezone $TIMEZONE
timedatectl set-ntp true

echo ""
echo "📊 Status do sistema:"
timedatectl status
echo ""

if systemctl is-active --quiet chrony; then
    print_success "✅ Chrony rodando e NTP configurado!"
else
    print_warning "⚠️ Chrony não está rodando. Verifique: systemctl status chrony"
    print_info "Tentando iniciar novamente..."
    systemctl restart chrony
    sleep 2
    if systemctl is-active --quiet chrony; then
        print_success "✅ Chrony iniciado com sucesso!"
    fi
fi

if command -v chronyc &> /dev/null; then
    echo ""
    echo "📡 Fontes de tempo:"
    chronyc sources -v 2>/dev/null || echo "  (aguardando sincronização...)"
fi

print_success "Timezone e NTP configurados com sucesso!"

# ============================================================
# BLOCO 3 — CONFIGURANDO /dev/shm (${SHM_SIZE})
# ============================================================
print_header "3. CONFIGURANDO /dev/shm (${SHM_SIZE})"

if mount | grep -q "/dev/shm"; then
    print_info "/dev/shm já está montado"
else
    print_warning "/dev/shm não montado. Montando..."
    mount -t tmpfs -o size=${SHM_SIZE} tmpfs /dev/shm
fi

mount -o remount,size=${SHM_SIZE} /dev/shm 2>/dev/null || true

if ! grep -q "tmpfs /dev/shm" /etc/fstab; then
    echo "tmpfs /dev/shm tmpfs defaults,size=${SHM_SIZE} 0 0" >> /etc/fstab
    print_info "Entrada adicionada no /etc/fstab"
fi

rm -rf /dev/shm/PostgreSQL.* 2>/dev/null
rm -rf /dev/shm/sem.* 2>/dev/null
rm -rf /dev/shm/.s.PGSQL.* 2>/dev/null
rm -rf /dev/shm/cgnat_logs 2>/dev/null

print_success "/dev/shm configurado com ${SHM_SIZE}"
df -h /dev/shm

# ============================================================
# BLOCO 4 — ATUALIZANDO SISTEMA
# ============================================================
print_header "4. ATUALIZANDO SISTEMA"
apt update
apt upgrade -y
print_success "Sistema atualizado"

# ============================================================
# BLOCO 5 — INSTALANDO PACOTES
# ============================================================
print_header "5. INSTALANDO PACOTES"

if command -v lsb_release &> /dev/null; then
    DEBIAN_VERSION=$(lsb_release -rs)
    DEBIAN_CODENAME=$(lsb_release -cs)
else
    if grep -q "bookworm" /etc/os-release 2>/dev/null; then
        DEBIAN_VERSION="12"
        DEBIAN_CODENAME="bookworm"
    elif grep -q "trixie" /etc/os-release 2>/dev/null; then
        DEBIAN_VERSION="13"
        DEBIAN_CODENAME="trixie"
    else
        DEBIAN_VERSION="13"
        DEBIAN_CODENAME="trixie"
    fi
fi

print_info "Detectado Debian ${DEBIAN_VERSION} (${DEBIAN_CODENAME})"

rm -f /etc/apt/sources.list.d/pgdg.list /usr/share/keyrings/pgdg.gpg
apt update && apt install -y curl gnupg ca-certificates postgresql-common
/usr/share/postgresql-common/pgdg/apt.postgresql.org.sh -y

print_info "Instalando pacotes base..."
apt update
apt install -y \
    sudo \
    wget vim htop net-tools \
    build-essential \
    python3 python3-pip python3-venv python3-psycopg2 \
    postgresql-15 postgresql-client-15 \
    logrotate \
    apache2 \
    sshpass \
    default-mysql-client \
    tcpdump \
    git \
    chrony \
    iotop \
    smartmontools \
    sysstat \
    php \
    php-pgsql \
    php-curl \
    php-mbstring

print_success "Pacotes base instalados"

print_info "Instalando postgresql-15-mysql-fdw..."
if ! dpkg -l 2>/dev/null | grep -q "postgresql-15-mysql-fdw"; then
    apt install -y postgresql-15-mysql-fdw
fi

print_success "Pacotes instalados"

# ============================================================
# BLOCO 6 — FIXANDO VERSÃO DO POSTGRESQL (DEFINITIVO)
# ============================================================
print_header "6. FIXANDO VERSÃO DO POSTGRESQL"

print_info "Removendo metapacote 'postgresql'..."
if dpkg -l 2>/dev/null | grep -q "^ii  postgresql "; then
    DEBIAN_FRONTEND=noninteractive dpkg -r --force-depends postgresql 2>/dev/null || true
fi

print_info "Removendo PostgreSQL 17/18..."
for VER in 17 18; do
    if pg_lsclusters 2>/dev/null | grep -q "${VER}.*online"; then
        print_info "Parando cluster PostgreSQL ${VER}..."
        systemctl stop postgresql@${VER}-main 2>/dev/null
        pg_dropcluster ${VER} main --stop 2>/dev/null
    fi
done

for VER in 17 18; do
    if dpkg -l 2>/dev/null | grep -q "postgresql-${VER}"; then
        print_info "Removendo PostgreSQL ${VER}..."
        DEBIAN_FRONTEND=noninteractive dpkg --remove --force-remove-reinstreq postgresql-${VER} 2>/dev/null || true
        DEBIAN_FRONTEND=noninteractive dpkg --remove --force-remove-reinstreq postgresql-client-${VER} 2>/dev/null || true
    fi
done

print_info "Removendo resíduos do PostgreSQL 17/18..."
for VER in 17 18; do
    if dpkg -l 2>/dev/null | grep -q "rc  postgresql-${VER}"; then
        print_info "Removendo resíduos do PostgreSQL ${VER}..."
        dpkg --purge postgresql-${VER} 2>/dev/null || true
        dpkg --purge postgresql-client-${VER} 2>/dev/null || true
    fi
done

print_info "Removendo metapacote residual..."
if dpkg -l 2>/dev/null | grep -q "rc  postgresql "; then
    dpkg --purge postgresql 2>/dev/null || true
fi

print_info "Corrigindo pacotes quebrados..."
apt --fix-broken install -y 2>/dev/null || true
apt autoremove -y 2>/dev/null || true
apt autoclean -y 2>/dev/null || true

print_info "Bloqueando PostgreSQL 16, 17 e 18..."
cat > /etc/apt/preferences.d/postgresql-hold << 'EOF'
Package: postgresql-16*
Pin: version *
Pin-Priority: -1

Package: postgresql-17*
Pin: version *
Pin-Priority: -1

Package: postgresql-18*
Pin: version *
Pin-Priority: -1

Package: postgresql-client-16*
Pin: version *
Pin-Priority: -1

Package: postgresql-client-17*
Pin: version *
Pin-Priority: -1

Package: postgresql-client-18*
Pin: version *
Pin-Priority: -1

Package: postgresql
Pin: version *
Pin-Priority: -1
EOF

print_info "Fixando PostgreSQL 15..."
apt-mark hold postgresql-15 postgresql-client-15 2>/dev/null || true

if apt-cache show postgresql-contrib-15 2>/dev/null | grep -q "Package: postgresql-contrib-15"; then
    apt-mark hold postgresql-contrib-15 2>/dev/null || true
else
    print_info "postgresql-contrib-15 não disponível - ignorando hold"
fi

print_success "Versão do PostgreSQL fixada (15) e PostgreSQL 17/18 removidos/bloqueados"

print_info "Verificando porta 5432..."
if ss -tlnp 2>/dev/null | grep -q ":5432"; then
    print_warning "⚠️ Porta 5432 ocupada! Liberando..."
    fuser -k 5432/tcp 2>/dev/null
    sleep 2
    if ss -tlnp 2>/dev/null | grep -q ":5432"; then
        print_error "❌ Não foi possível liberar a porta 5432!"
    else
        print_success "✅ Porta 5432 liberada com sucesso!"
    fi
else
    print_success "✅ Porta 5432 disponível!"
fi

if pg_lsclusters 2>/dev/null | grep -q "^15[[:space:]]\+main"; then
    print_info "Cluster PostgreSQL 15 já existe, iniciando..."
    systemctl start postgresql@15-main
    print_success "✅ PostgreSQL 15 iniciado!"
else
    print_info "Criando cluster PostgreSQL 15..."
    pg_createcluster 15 main --start -u postgres -p 5432
    systemctl start postgresql@15-main
fi

print_info "Verificando instalação final..."
echo ""
echo "📊 Pacotes PostgreSQL instalados:"
dpkg -l 2>/dev/null | grep postgresql | grep -E "postgresql-[0-9]+" || print_info "✅ Apenas PostgreSQL 15 instalado"
echo ""
echo "📊 Clusters PostgreSQL:"
pg_lsclusters
echo ""
echo "📊 Status do PostgreSQL 15:"
systemctl status postgresql@15-main --no-pager | head -5

print_success "✅ PostgreSQL 15 fixado com sucesso!"

# ============================================================
# BLOCO 7 — CRIANDO DIRETÓRIOS
# ============================================================
print_header "7. CRIANDO DIRETÓRIOS"

mkdir -p /opt/cgnat
mkdir -p /var/www/html/cgnat
mkdir -p /var/log/cgnat
mkdir -p /backup/cgnat
mkdir -p /var/run/cgnat
mkdir -p /etc/cgnat

chown -R www-data:www-data /var/www/html/cgnat 2>/dev/null || true
chown -R root:root /opt/cgnat 2>/dev/null || true
chown -R root:root /var/log/cgnat 2>/dev/null || true
chown -R postgres:postgres /backup/cgnat 2>/dev/null || true
chmod -R 755 /opt/cgnat /var/www/html/cgnat /var/log/cgnat 2>/dev/null || true
chmod 700 /etc/cgnat

print_success "Diretórios criados"

# ============================================================
# BLOCO 8 — VERIFICANDO /dev/shm
# ============================================================
print_header "8. VERIFICANDO /dev/shm"

print_info "Limpando arquivos temporários do PostgreSQL..."
rm -rf /dev/shm/PostgreSQL.* 2>/dev/null
rm -rf /dev/shm/sem.* 2>/dev/null
rm -rf /dev/shm/.s.PGSQL.* 2>/dev/null

df -h /dev/shm
print_success "/dev/shm verificado e limpo"

# ============================================================
# BLOCO 9 — CONFIGURANDO POSTGRESQL (OTIMIZADO)
# ============================================================
print_header "9. CONFIGURANDO POSTGRESQL"

systemctl stop postgresql 2>/dev/null || true
systemctl stop postgresql@15-main 2>/dev/null || true
systemctl stop postgresql@17-main 2>/dev/null || true

pg_dropcluster 15 main --stop 2>/dev/null || true
rm -rf /var/lib/postgresql/15/main 2>/dev/null || true
rm -f /var/run/postgresql/.s.PGSQL.5432 2>/dev/null || true
rm -f /var/run/postgresql/.s.PGSQL.5432.lock 2>/dev/null || true

pg_createcluster 15 main --start -u postgres -p 5432

CONF_FILE="/etc/postgresql/15/main/postgresql.conf"
if [ -f "$CONF_FILE" ]; then
    sed -i "s/^port =.*/port = 5432/" "$CONF_FILE" 2>/dev/null || echo "port = 5432" >> "$CONF_FILE"

    echo "" >> "$CONF_FILE"
    echo "# ============================================================" >> "$CONF_FILE"
    echo "# OTIMIZAÇÕES CGNAT" >> "$CONF_FILE"
    echo "# ============================================================" >> "$CONF_FILE"
    echo "shared_buffers = 256MB" >> "$CONF_FILE"
    echo "effective_cache_size = 768MB" >> "$CONF_FILE"
    echo "maintenance_work_mem = 64MB" >> "$CONF_FILE"
    echo "checkpoint_completion_target = 0.9" >> "$CONF_FILE"
    echo "wal_buffers = 16MB" >> "$CONF_FILE"
    echo "default_statistics_target = 100" >> "$CONF_FILE"
    echo "random_page_cost = 1.1" >> "$CONF_FILE"
    echo "effective_io_concurrency = 200" >> "$CONF_FILE"
    echo "work_mem = 4MB" >> "$CONF_FILE"
    echo "min_wal_size = 128MB" >> "$CONF_FILE"
    echo "max_wal_size = 1GB" >> "$CONF_FILE"

    echo "" >> "$CONF_FILE"
    echo "# ============================================================" >> "$CONF_FILE"
    echo "# AUTOVACUUM OTIMIZADO PARA CGNAT" >> "$CONF_FILE"
    echo "# ============================================================" >> "$CONF_FILE"
    echo "autovacuum = on" >> "$CONF_FILE"
    echo "autovacuum_vacuum_scale_factor = 0.01" >> "$CONF_FILE"
    echo "autovacuum_vacuum_threshold = 1000" >> "$CONF_FILE"
    echo "autovacuum_analyze_scale_factor = 0.005" >> "$CONF_FILE"
    echo "autovacuum_naptime = 30s" >> "$CONF_FILE"
    echo "autovacuum_max_workers = 4" >> "$CONF_FILE"
    echo "autovacuum_freeze_max_age = 500000000" >> "$CONF_FILE"
    echo "autovacuum_multixact_freeze_max_age = 500000000" >> "$CONF_FILE"

    echo "" >> "$CONF_FILE"
    echo "# ============================================================" >> "$CONF_FILE"
    echo "# PROTEÇÃO CONTRA CORRUPÇÃO E COMPRESSÃO LZ4" >> "$CONF_FILE"
    echo "# ============================================================" >> "$CONF_FILE"
    echo "wal_level = minimal" >> "$CONF_FILE"
    echo "max_wal_senders = 0" >> "$CONF_FILE"
    echo "fsync = on" >> "$CONF_FILE"
    echo "synchronous_commit = off" >> "$CONF_FILE"
    echo "wal_sync_method = fdatasync" >> "$CONF_FILE"
    echo "full_page_writes = on" >> "$CONF_FILE"
    echo "wal_compression = lz4" >> "$CONF_FILE"
    echo "default_toast_compression = lz4" >> "$CONF_FILE"
fi

systemctl start postgresql@15-main
systemctl enable postgresql@15-main
sleep 5

if ! systemctl is-active --quiet postgresql@15-main; then
    print_error "Não foi possível iniciar o PostgreSQL"
    pg_lsclusters
    exit 1
fi

print_success "PostgreSQL 15 rodando na porta 5432"

# ============================================================
# BLOCO 10 — CRIANDO USUÁRIOS E BANCO
# ============================================================
print_header "10. CRIANDO USUÁRIOS E BANCO"

sudo -u postgres psql -c "CREATE USER cgnat_sync WITH PASSWORD '${DB_PASS_SYNC}';" 2>/dev/null || true
sudo -u postgres psql -c "CREATE USER cgnat_admin WITH PASSWORD '${DB_PASS_CGNAT}';" 2>/dev/null || true
sudo -u postgres psql -c "CREATE DATABASE cgnat_logs OWNER cgnat_sync;" 2>/dev/null || true
sudo -u postgres psql -c "GRANT ALL PRIVILEGES ON DATABASE cgnat_logs TO cgnat_sync;" 2>/dev/null || true
sudo -u postgres psql -c "GRANT ALL PRIVILEGES ON DATABASE cgnat_logs TO cgnat_admin;" 2>/dev/null || true
sudo -u postgres psql -d cgnat_logs -c "CREATE EXTENSION IF NOT EXISTS dblink;" 2>/dev/null || true

# 10.1 Criar arquivo de ambiente com credenciais
cat > /etc/cgnat/db.env << EOF
# ============================================================
# CREDENCIAIS DO BANCO CGNAT
# ============================================================
DB_HOST=localhost
DB_NAME=cgnat_logs
DB_USER=cgnat_sync
DB_PASS_SYNC='${DB_PASS_SYNC}'
DB_USER_ADMIN=cgnat_admin
DB_PASS_CGNAT='${DB_PASS_CGNAT}'
EOF

chmod 600 /etc/cgnat/db.env
chown root:root /etc/cgnat/db.env

print_success "Usuários, banco e arquivo de ambiente criados"

# ============================================================
# BLOCO 11 — CRIANDO TABELAS (VERSÃO ENXUTA IPv6 - LGPD)
# ============================================================
print_header "11. CRIANDO TABELAS"

cd /tmp && sudo -u postgres psql -d cgnat_logs << 'EOF'
CREATE TABLE IF NOT EXISTS clientes (
    id BIGSERIAL PRIMARY KEY,
    login VARCHAR(100) NOT NULL UNIQUE,
    nome TEXT,
    ip_privado INET NOT NULL,
    ipv6_prefix TEXT,
    ipv6_address TEXT,
    ipv6_atualizado TIMESTAMP,
    ativo BOOLEAN DEFAULT TRUE,
    data_inativacao TIMESTAMP,
    criado_em TIMESTAMP DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS historico_ipv6 (
    id BIGSERIAL PRIMARY KEY,
    login VARCHAR(100) NOT NULL,
    ipv6_prefix VARCHAR(50) NOT NULL,
    ipv6_address VARCHAR(50),
    data_inicio TIMESTAMP NOT NULL,
    data_fim TIMESTAMP,
    ativo BOOLEAN DEFAULT TRUE,
    criado_em TIMESTAMP DEFAULT NOW(),
    atualizado_em TIMESTAMP DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS lgpd_audit (
    id BIGSERIAL PRIMARY KEY,
    usuario VARCHAR(100) NOT NULL,
    ip_consultado INET,
    porta_consultada INTEGER,
    data_consulta TIMESTAMP DEFAULT NOW(),
    motivo TEXT,
    protocolo_judicial VARCHAR(50),
    ip_privado INET,
    cliente_nome TEXT,
    ipv6_cliente INET,
    log_data_hora TIMESTAMP,
    log_acao VARCHAR(10),
    log_destino TEXT,
    log_protocolo VARCHAR(10),
    resultado_registros INTEGER,
    ip_origem_consulta INET,
    user_agent TEXT
);

CREATE TABLE IF NOT EXISTS usuarios (
    id BIGSERIAL PRIMARY KEY,
    usuario VARCHAR(50) NOT NULL UNIQUE,
    senha_hash TEXT NOT NULL,
    nome_completo VARCHAR(100),
    perfil VARCHAR(20) DEFAULT 'operador',
    ativo BOOLEAN DEFAULT TRUE,
    ultimo_acesso TIMESTAMP,
    criado_em TIMESTAMP DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_clientes_ip_privado ON clientes(ip_privado);
CREATE INDEX IF NOT EXISTS idx_clientes_login ON clientes(login);
CREATE INDEX IF NOT EXISTS idx_clientes_ipv6 ON clientes(ipv6_prefix);
CREATE INDEX IF NOT EXISTS idx_historico_ipv6_login ON historico_ipv6(login);
CREATE INDEX IF NOT EXISTS idx_historico_ipv6_prefix ON historico_ipv6(ipv6_prefix);
CREATE INDEX IF NOT EXISTS idx_historico_ipv6_upper_prefix ON historico_ipv6(UPPER(ipv6_prefix), data_inicio, data_fim);
CREATE INDEX IF NOT EXISTS idx_historico_ipv6_ativo ON historico_ipv6(ativo) WHERE ativo = TRUE;
CREATE INDEX IF NOT EXISTS idx_historico_ipv6_data_brin ON historico_ipv6 USING BRIN (data_inicio);
CREATE INDEX IF NOT EXISTS idx_lgpd_data ON lgpd_audit(data_consulta);
CREATE INDEX IF NOT EXISTS idx_lgpd_cliente ON lgpd_audit(cliente_nome);
CREATE INDEX IF NOT EXISTS idx_lgpd_ipv6 ON lgpd_audit(ipv6_cliente);
CREATE INDEX IF NOT EXISTS idx_usuarios_usuario ON usuarios(usuario);


INSERT INTO usuarios (usuario, senha_hash, nome_completo, perfil) VALUES
('admin', '$2y$12$flF1WGlmAgbIV6ggRGssTu/Ibxgc/UFOV8J8OIpiB8TONZzuykXBO', 'Administrador', 'admin'),
('juridico', '$2y$12$flF1WGlmAgbIV6ggRGssTu/Ibxgc/UFOV8J8OIpiB8TONZzuykXBO', 'Departamento Jurídico', 'juridico'),
('operador', '$2y$12$flF1WGlmAgbIV6ggRGssTu/Ibxgc/UFOV8J8OIpiB8TONZzuykXBO', 'Operador', 'operador')
ON CONFLICT (usuario) DO NOTHING;

GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA public TO cgnat_admin;
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public TO cgnat_admin;
GRANT ALL PRIVILEGES ON ALL TABLES IN SCHEMA public TO cgnat_sync;
GRANT ALL PRIVILEGES ON ALL SEQUENCES IN SCHEMA public TO cgnat_sync;
EOF

print_success "Tabelas IPv6 criadas com sucesso"

# ============================================================
# BLOCO 12 — AMBIENTE PYTHON
# ============================================================
print_header "12. CONFIGURANDO AMBIENTE PYTHON"

cd /opt/cgnat
python3 -m venv venv
source venv/bin/activate
pip install psycopg2-binary python-dateutil
pip freeze > requirements.txt
deactivate

print_success "Ambiente Python configurado"

# ============================================================
# BLOCO 13 — SINCRONIZAÇÃO IPv6 DO MIKROTIK (RouterOS v6 e v7)
# ============================================================
print_header "13. CONFIGURANDO SINCRONIZAÇÃO IPv6 DO MIKROTIK"

cat >> /etc/cgnat/db.env << EOF
MIKROTIK_IP='${MIKROTIK_IP}'
MIKROTIK_USER='${MIKROTIK_USER}'
MIKROTIK_PASS='${MIKROTIK_PASS}'
MIKROTIK_PORT='${MIKROTIK_PORT}'
EOF

cat > /usr/local/bin/sync_ipv6_mikrotik.sh << 'EOF'
#!/bin/bash
set -e

if [ -f /etc/cgnat/db.env ]; then
    source /etc/cgnat/db.env
fi

DB_HOST="${DB_HOST:-localhost}"
DB_NAME="${DB_NAME:-cgnat_logs}"
DB_USER="${DB_USER:-cgnat_sync}"
DB_PASS="${DB_PASS_SYNC}"

TMP_FILE="/tmp/mikrotik_ipv6_leases_$$.txt"
PPP_FILE="/tmp/mikrotik_ppp_active_$$.txt"
PARSED_FILE="/tmp/mikrotik_ipv6_parsed_$$.csv"
LOG_FILE="/var/log/cgnat/sync_ipv6.log"

log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1" >> "$LOG_FILE"
}

log "========================================"
log "Iniciando sincronização IPv6 + IPv4 do Mikrotik (${MIKROTIK_IP}:${MIKROTIK_PORT})..."

sshpass -p "${MIKROTIK_PASS}" ssh \
    -o StrictHostKeyChecking=no \
    -o UserKnownHostsFile=/dev/null \
    -o LogLevel=ERROR \
    -o ConnectTimeout=10 \
    -p "${MIKROTIK_PORT}" \
    "${MIKROTIK_USER}@${MIKROTIK_IP}" \
    "/ipv6 dhcp-server binding print detail terse without-paging where status=bound" > "$TMP_FILE" 2>> "$LOG_FILE" || {
    log "❌ Falha ao conectar no Mikrotik (${MIKROTIK_IP}:${MIKROTIK_PORT})"
    rm -f "$TMP_FILE"
    exit 1
}

if [ ! -s "$TMP_FILE" ]; then
    log "⚠️ Nenhum binding IPv6 ativo retornado pelo Mikrotik"
    rm -f "$TMP_FILE"
    exit 0
fi

# Coletar sessões PPPoE ativas para capturar o IPv4 real (inclusive de secrets locais)
sshpass -p "${MIKROTIK_PASS}" ssh \
    -o StrictHostKeyChecking=no \
    -o UserKnownHostsFile=/dev/null \
    -o LogLevel=ERROR \
    -o ConnectTimeout=10 \
    -p "${MIKROTIK_PORT}" \
    "${MIKROTIK_USER}@${MIKROTIK_IP}" \
    "/ppp active print terse without-paging" > "$PPP_FILE" 2>/dev/null || true

awk '
FILENAME == ARGV[1] {
    user = ""; ip4 = "";
    if (match($0, /name=[^ ]+/)) {
        user = substr($0, RSTART + 5, RLENGTH - 5);
    }
    if (match($0, /address=[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/)) {
        ip4 = substr($0, RSTART + 8, RLENGTH - 8);
    }
    gsub(/\r/, "", user);
    gsub(/\r/, "", ip4);
    if (user != "" && ip4 != "") {
        ppp_ip[user] = ip4;
    }
    next;
}
{
    ipv6 = ""; login = "";
    if (match($0, /address=[^ ]+/)) {
        ipv6 = substr($0, RSTART + 8, RLENGTH - 8);
    }
    if (match($0, /server=<pppoe-[^>]+>/)) {
        login = substr($0, RSTART + 14, RLENGTH - 15);
    } else if (match($0, /server=<[^>]+>/)) {
        login = substr($0, RSTART + 8, RLENGTH - 9);
    }
    gsub(/\r/, "", ipv6);
    gsub(/\r/, "", login);
    if (ipv6 != "" && login != "") {
        ip4 = (login in ppp_ip) ? ppp_ip[login] : "0.0.0.0";
        print login "," ipv6 "," ipv6 "," ip4;
    }
}
' "$PPP_FILE" "$TMP_FILE" > "$PARSED_FILE" 2>> "$LOG_FILE"

if [ ! -s "$PARSED_FILE" ]; then
    log "⚠️ Parse não retornou registros válidos"
    rm -f "$TMP_FILE" "$PPP_FILE" "$PARSED_FILE"
    exit 0
fi

LEASES=$(wc -l < "$PARSED_FILE")
log "Bindings IPv6 extraídos: ${LEASES}"

cd /tmp && sudo -u postgres psql -d "$DB_NAME" -q << SQL 2>> "$LOG_FILE"
BEGIN;

CREATE TEMP TABLE temp_leases (
    login text,
    ipv6_prefix text,
    ipv6_address text,
    ip_privado text
);

COPY temp_leases (login, ipv6_prefix, ipv6_address, ip_privado)
FROM '${PARSED_FILE}'
DELIMITER ','
CSV;

-- 1. Encerrar registros de quem desconectou ou mudou de prefixo
UPDATE historico_ipv6 h
SET data_fim = NOW(),
    ativo = false,
    atualizado_em = NOW()
WHERE h.ativo = true
AND NOT EXISTS (
    SELECT 1 FROM temp_leases t
    WHERE t.login = h.login AND t.ipv6_prefix::cidr = h.ipv6_prefix::cidr
);

-- 2. Abrir novo registro para prefixos recém-alocados
INSERT INTO historico_ipv6 (login, ipv6_prefix, ipv6_address, data_inicio, ativo)
SELECT
    t.login,
    t.ipv6_prefix,
    t.ipv6_address,
    NOW(),
    true
FROM temp_leases t
WHERE NOT EXISTS (
    SELECT 1 FROM historico_ipv6 h
    WHERE h.login = t.login
    AND h.ipv6_prefix::cidr = t.ipv6_prefix::cidr
    AND h.ativo = true
);

-- 3. Atualizar timestamp e tabela clientes (com IPv4 do /ppp active)
UPDATE historico_ipv6 SET atualizado_em = NOW() WHERE ativo = true;

UPDATE clientes c
SET ipv6_prefix = t.ipv6_prefix,
    ipv6_address = t.ipv6_address,
    ipv6_atualizado = NOW(),
    ip_privado = CASE WHEN t.ip_privado <> '0.0.0.0' THEN t.ip_privado::inet ELSE c.ip_privado END
FROM temp_leases t
WHERE c.login = t.login
AND (
    c.ipv6_prefix IS DISTINCT FROM t.ipv6_prefix
    OR (t.ip_privado <> '0.0.0.0' AND c.ip_privado IS DISTINCT FROM t.ip_privado::inet)
);

INSERT INTO clientes (login, nome, ip_privado, ipv6_prefix, ipv6_address, ipv6_atualizado, ativo)
SELECT
    t.login,
    t.login,
    t.ip_privado::inet,
    t.ipv6_prefix,
    t.ipv6_address,
    NOW(),
    true
FROM temp_leases t
WHERE NOT EXISTS (SELECT 1 FROM clientes c WHERE c.login = t.login);

COMMIT;
SQL

rm -f "$TMP_FILE" "$PPP_FILE" "$PARSED_FILE"
log "Sincronização IPv6 + IPv4 concluída com sucesso (${LEASES} bindings)."
EOF
chmod +x /usr/local/bin/sync_ipv6_mikrotik.sh

print_success "Script de sincronização IPv6 do Mikrotik criado"

# ============================================================
# BLOCO 14 — CRIANDO ARQUIVOS PHP
# ============================================================
print_header "14. CRIANDO ARQUIVOS PHP"

# 14.1 CONFIG.PHP (COM expansão de variáveis do instalador)
cat > /var/www/html/cgnat/config.php << EOF
<?php
define('DB_HOST', 'localhost');
define('DB_NAME', 'cgnat_logs');
define('DB_USER', 'cgnat_admin');
define('DB_PASS', '${DB_PASS_CGNAT}');
define('MK_AUTH_HOST', '${MK_AUTH_IP}');
define('MK_AUTH_DB', '${MK_AUTH_DB_TABLE}');
define('MK_AUTH_USER', '${MK_AUTH_USER}');
define('MK_AUTH_PASS', '${MK_AUTH_DB_PASS}');
date_default_timezone_set('${TIMEZONE}');
if (session_status() == PHP_SESSION_NONE) {
    session_start();
}
?>
EOF

# 14.2 HEADERS.PHP
cat > /var/www/html/cgnat/headers.php << 'EOF'
<?php
header('Cache-Control: no-store, no-cache, must-revalidate, max-age=0');
header('Cache-Control: post-check=0, pre-check=0', false);
header('Pragma: no-cache');
header('Expires: Thu, 01 Jan 1970 00:00:00 GMT');
?>
EOF

# 14.3 FUNCTIONS.PHP
cat > /var/www/html/cgnat/functions.php << 'EOF'
<?php
require_once 'config.php';

function getDBConnection() {
    try {
        $pdo = new PDO(
            "pgsql:host=" . DB_HOST . ";dbname=" . DB_NAME,
            DB_USER,
            DB_PASS
        );
        $pdo->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
        return $pdo;
    } catch (PDOException $e) {
        die("Erro de conexão PostgreSQL: " . $e->getMessage());
    }
}

function getMKAUTHConnection() {
    try {
        $pdo = new PDO(
            "mysql:host=" . MK_AUTH_HOST . ";dbname=" . MK_AUTH_DB,
            MK_AUTH_USER,
            MK_AUTH_PASS
        );
        $pdo->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);
        return $pdo;
    } catch (PDOException $e) {
        return null;
    }
}

function registrarAuditoria($usuario, $ip_publico, $porta, $motivo, $protocolo) {
    try {
        $db = getDBConnection();
        $stmt = $db->prepare("
            INSERT INTO lgpd_audit (
                usuario, ip_consultado, porta_consultada,
                motivo, protocolo_judicial, data_consulta,
                ip_origem_consulta, user_agent
            ) VALUES (?, ?, ?, ?, ?, NOW(), ?, ?)
        ");
        $stmt->execute([
            $usuario,
            $ip_publico,
            $porta,
            $motivo,
            $protocolo,
            $_SERVER['REMOTE_ADDR'] ?? 'unknown',
            $_SERVER['HTTP_USER_AGENT'] ?? 'unknown'
        ]);
        return true;
    } catch (Exception $e) {
        error_log("Erro ao registrar auditoria: " . $e->getMessage());
        return false;
    }
}
?>
EOF

# 14.4 AUTH.PHP
cat > /var/www/html/cgnat/auth.php << 'EOF'
<?php
require_once 'config.php';
require_once 'functions.php';

function verificarLogin($usuario, $senha) {
    try {
        $db = getDBConnection();
        $stmt = $db->prepare("
            SELECT id, usuario, senha_hash, nome_completo, perfil, ativo
            FROM usuarios
            WHERE usuario = ? AND ativo = true
        ");
        $stmt->execute([$usuario]);
        $user = $stmt->fetch(PDO::FETCH_ASSOC);

        if (!$user) {
            return false;
        }

        if (password_verify($senha, $user['senha_hash'])) {
            if (session_status() == PHP_SESSION_NONE) {
                session_start();
            }

            $_SESSION['user_id'] = $user['id'];
            $_SESSION['usuario'] = $user['usuario'];
            $_SESSION['nome_completo'] = $user['nome_completo'] ?? $user['usuario'];
            $_SESSION['perfil'] = $user['perfil'];
            $_SESSION['logado'] = true;

            $stmt = $db->prepare("UPDATE usuarios SET ultimo_acesso = NOW() WHERE id = ?");
            $stmt->execute([$user['id']]);

            return true;
        }

        return false;
    } catch (Exception $e) {
        error_log("Erro no login: " . $e->getMessage());
        return false;
    }
}

function verificarPermissao($perfil_necessario = null) {
    if (session_status() == PHP_SESSION_NONE) {
        session_start();
    }

    if (!isset($_SESSION['usuario']) || !isset($_SESSION['logado'])) {
        header('Location: login.php');
        exit;
    }

    if ($perfil_necessario && $_SESSION['perfil'] != 'admin' && $_SESSION['perfil'] != $perfil_necessario) {
        header('Location: index.php?erro=permissao');
        exit;
    }
}
?>
EOF

# 14.5 LOGIN.PHP
cat > /var/www/html/cgnat/login.php << 'EOF'
<?php
if (session_status() == PHP_SESSION_NONE) {
    session_start();
}

if (isset($_SESSION['usuario']) && isset($_SESSION['logado'])) {
    header('Location: index.php');
    exit;
}

require_once 'config.php';
require_once 'functions.php';
require_once 'auth.php';

$erro = '';

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $usuario = $_POST['usuario'] ?? '';
    $senha = $_POST['senha'] ?? '';

    if (empty($usuario) || empty($senha)) {
        $erro = '❌ Preencha todos os campos.';
    } else {
        if (verificarLogin($usuario, $senha)) {
            header('Location: index.php');
            exit;
        } else {
            $erro = '❌ Usuário ou senha inválidos.';
        }
    }
}
?>
<!DOCTYPE html>
<html>
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Login - LGPD IPv6</title>
    <style>
        * { margin: 0; padding: 0; box-sizing: border-box; }
        body {
            font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif;
            background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
            min-height: 100vh;
            display: flex;
            align-items: center;
            justify-content: center;
            padding: 20px;
        }
        .login-box {
            background: white;
            padding: 40px;
            border-radius: 15px;
            box-shadow: 0 20px 60px rgba(0,0,0,0.3);
            width: 100%;
            max-width: 400px;
        }
        h1 {
            text-align: center;
            color: #333;
            margin-bottom: 30px;
        }
        h1 small {
            display: block;
            font-size: 14px;
            font-weight: normal;
            color: #888;
            margin-top: 5px;
        }
        .form-group { margin-bottom: 20px; }
        label { display: block; font-weight: 600; margin-bottom: 5px; color: #555; }
        input {
            width: 100%;
            padding: 12px;
            border: 2px solid #e0e0e0;
            border-radius: 8px;
            font-size: 14px;
        }
        input:focus { border-color: #667eea; outline: none; }
        .btn {
            width: 100%;
            background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
            color: white;
            border: none;
            padding: 15px;
            border-radius: 8px;
            font-size: 16px;
            font-weight: 600;
            cursor: pointer;
        }
        .btn:hover { transform: scale(1.02); }
        .alert {
            padding: 12px;
            border-radius: 8px;
            margin-bottom: 20px;
            text-align: center;
        }
        .alert-danger { background: #f8d7da; color: #721c24; border: 1px solid #f5c6cb; }
        .info {
            text-align: center;
            margin-top: 20px;
            font-size: 12px;
            color: #888;
        }
        .info span {
            display: inline-block;
            background: #f0f0f0;
            padding: 2px 10px;
            border-radius: 4px;
            margin: 2px;
            color: #667eea;
            font-weight: bold;
        }
    </style>
</head>
<body>
    <div class="login-box">
        <h1>🔐 LGPD IPv6<small>Sistema de Consulta</small></h1>
        <?php if ($erro): ?>
        <div class="alert alert-danger"><?php echo $erro; ?></div>
        <?php endif; ?>
        <form method="POST">
            <div class="form-group">
                <label>Usuário</label>
                <input type="text" name="usuario" required autofocus>
            </div>
            <div class="form-group">
                <label>Senha</label>
                <input type="password" name="senha" required>
            </div>
            <button type="submit" class="btn">Entrar</button>
        </form>
        <div class="info">Credenciais: <span>admin</span> <span>juridico</span> <span>operador</span></div>
    </div>
</body>
</html>
EOF

# 14.6 LOGOUT.PHP
cat > /var/www/html/cgnat/logout.php << 'EOF'
<?php
session_start();
session_destroy();
header('Location: login.php');
exit;
?>
EOF

# 14.7 MENU.PHP
cat > /var/www/html/cgnat/menu.php << 'EOF'
<?php
$current_page = basename($_SERVER['PHP_SELF']);
$usuario_nome = $_SESSION['nome_completo'] ?? $_SESSION['usuario'] ?? 'Usuário';
$perfil = $_SESSION['perfil'] ?? 'operador';
?>
<style>
.navbar-cgnat {
    background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
    padding: 10px 20px;
    border-radius: 8px;
    margin-bottom: 20px;
    display: flex;
    justify-content: space-between;
    align-items: center;
    flex-wrap: wrap;
}
.navbar-cgnat .logo { font-size: 20px; font-weight: bold; color: white; text-decoration: none; }
.navbar-cgnat .nav-links { display: flex; gap: 10px; align-items: center; flex-wrap: wrap; }
.navbar-cgnat .nav-links a {
    color: rgba(255,255,255,0.8);
    text-decoration: none;
    padding: 6px 12px;
    border-radius: 5px;
    transition: all 0.3s;
    font-size: 14px;
}
.navbar-cgnat .nav-links a:hover { background: rgba(255,255,255,0.2); color: white; }
.navbar-cgnat .nav-links a.active { background: rgba(255,255,255,0.25); color: white; }
.navbar-cgnat .nav-links .user-info { color: rgba(255,255,255,0.9); padding: 6px 12px; font-size: 13px; }
.navbar-cgnat .nav-links .logout-btn {
    background: #dc3545;
    color: white;
    padding: 6px 15px;
    border-radius: 5px;
    text-decoration: none;
    font-size: 13px;
}
.navbar-cgnat .nav-links .logout-btn:hover { background: #c82333; }
@media (max-width: 768px) {
    .navbar-cgnat { flex-direction: column; gap: 10px; }
    .navbar-cgnat .nav-links { justify-content: center; }
}
</style>
<div class="navbar-cgnat">
    <a href="index.php" class="logo">📡 WEBLINE - LGPD IPv6 MIKROTIK SERVER</a>
    <div class="nav-links">
        <span class="user-info">👤 <?php echo htmlspecialchars($usuario_nome); ?></span>
        <a href="index.php" class="<?php echo $current_page == 'index.php' ? 'active' : ''; ?>">🏠 Início</a>
        <a href="dashboard.php" class="<?php echo $current_page == 'dashboard.php' ? 'active' : ''; ?>">📊 Dashboard</a>
        <a href="consultar.php" class="<?php echo $current_page == 'consultar.php' ? 'active' : ''; ?>">🔍 Consultar</a>
        <?php if ($perfil == 'admin' || $perfil == 'juridico'): ?>
        <a href="relatorios.php" class="<?php echo $current_page == 'relatorios.php' ? 'active' : ''; ?>">📋 Relatórios</a>
        <?php endif; ?>
        <?php if ($perfil == 'admin'): ?>
        <a href="admin.php" class="<?php echo $current_page == 'admin.php' ? 'active' : ''; ?>">⚙️ Admin</a>
        <?php endif; ?>
        <a href="logout.php" class="logout-btn">🚪 Sair</a>
    </div>
</div>
EOF

# 14.8 INDEX.PHP
cat > /var/www/html/cgnat/index.php << 'EOF'
<?php
require_once 'headers.php';
require_once 'auth.php';
verificarPermissao();
require_once 'functions.php';

$db = getDBConnection();

$stmt = $db->query("SELECT COUNT(*) FROM historico_ipv6");
$total_logs = $stmt->fetchColumn();

$stmt = $db->query("SELECT COUNT(DISTINCT ipv6_prefix) FROM historico_ipv6 WHERE ativo = TRUE");
$ipv6_ativos = $stmt->fetchColumn();

$stmt = $db->query("SELECT COUNT(*) FROM clientes");
$total_clientes = $stmt->fetchColumn();

$stmt = $db->query("SELECT COUNT(*) FROM lgpd_audit WHERE DATE(data_consulta) = CURRENT_DATE");
$consultas_hoje = $stmt->fetchColumn();

$disco_info = shell_exec("df -Ph / | awk 'NR==2 {print $2,$3,$4,$5}'");
$disco_parts = preg_split('/\s+/', trim($disco_info));
$disco_total = $disco_parts[0] ?? 'N/A';
$disco_usado = $disco_parts[1] ?? 'N/A';
$disco_livre = $disco_parts[2] ?? 'N/A';
$disco_uso = $disco_parts[3] ?? 'N/A';

try {
    $stmt = $db->query("SELECT pg_size_pretty(pg_database_size('cgnat_logs')) as tamanho");
    $result = $stmt->fetch(PDO::FETCH_ASSOC);
    $tamanho_db = $result['tamanho'] ?? 'N/A';
} catch (Exception $e) {
    $tamanho_db = 'N/A';
}

function getUptime() {
    $uptime = shell_exec("cat /proc/uptime");
    $uptime = explode(" ", $uptime);
    $seconds = intval($uptime[0]);

    $days = floor($seconds / 86400);
    $seconds -= $days * 86400;
    $hours = floor($seconds / 3600);
    $seconds -= $hours * 3600;
    $minutes = floor($seconds / 60);
    $seconds -= $minutes * 60;

    $result = '';
    if ($days > 0) {
        $result .= $days . 'd ';
    }
    $result .= sprintf("%02dh %02dm %02ds", $hours, $minutes, $seconds);

    $boot_time = shell_exec("date -d @$(($(date +%s) - $(cat /proc/uptime | cut -d' ' -f1 | cut -d'.' -f1))) '+%d/%m/%Y %H:%M:%S'");

    return [
        'uptime' => $result,
        'boot' => trim($boot_time)
    ];
}

$uptime_info = getUptime();

include 'menu.php';
?>
<!DOCTYPE html>
<html>
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>MIKROTIK LGPD IPv6 - Início</title>
    <meta http-equiv="Cache-Control" content="no-cache, no-store, must-revalidate">
    <meta http-equiv="Pragma" content="no-cache">
    <meta http-equiv="Expires" content="0">
    <style>
        * { margin: 0; padding: 0; box-sizing: border-box; }
        body { font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif; background: #f5f5f5; padding: 20px; }
        .container { max-width: 1200px; margin: 0 auto; }

        .header-index {
            display: flex;
            justify-content: space-between;
            align-items: center;
            background: white;
            border-radius: 12px;
            padding: 20px 30px;
            box-shadow: 0 2px 12px rgba(0,0,0,0.08);
            margin-bottom: 30px;
            flex-wrap: wrap;
            gap: 15px;
        }
        .header-index .welcome h1 {
            color: #333;
            font-size: 22px;
            font-weight: 600;
        }
        .header-index .welcome h1 .user {
            color: #667eea;
            font-weight: 700;
        }
        .header-index .welcome p {
            color: #888;
            font-size: 14px;
            margin-top: 2px;
        }
        .header-index .welcome .perfil {
            color: #aaa;
            font-size: 13px;
            margin-top: 2px;
        }
        .header-index .welcome .uptime {
            color: #27ae60;
            font-size: 13px;
            margin-top: 5px;
            background: #e8f5e9;
            padding: 4px 12px;
            border-radius: 20px;
            display: inline-block;
        }
        .header-index .welcome .uptime .label {
            color: #888;
        }
        .header-index .welcome .uptime .time {
            font-weight: 700;
            color: #27ae60;
        }

        .disco-card-header {
            background: linear-gradient(135deg, #f8f9fa 0%, #e9ecef 100%);
            border-radius: 12px;
            padding: 14px 24px;
            min-width: 180px;
            border: 1px solid #e9ecef;
            text-align: center;
            flex-shrink: 0;
            box-shadow: 0 1px 4px rgba(0,0,0,0.04);
        }
        .disco-card-header .numero {
            font-size: 28px;
            font-weight: 700;
            color: #333;
        }
        .disco-card-header .numero .total {
            font-size: 18px;
            color: #bbb;
            font-weight: 400;
        }
        .disco-card-header .barra {
            width: 100%;
            height: 6px;
            background: #dee2e6;
            border-radius: 4px;
            overflow: hidden;
            margin: 8px 0 6px 0;
        }
        .disco-card-header .barra-fill {
            height: 100%;
            border-radius: 4px;
            transition: width 0.6s ease;
        }
        .disco-card-header .barra-fill.verde { background: linear-gradient(90deg, #27ae60, #2ecc71); }
        .disco-card-header .barra-fill.amarelo { background: linear-gradient(90deg, #f39c12, #f1c40f); }
        .disco-card-header .barra-fill.vermelho { background: linear-gradient(90deg, #e74c3c, #c0392b); }
        .disco-card-header .label {
            color: #888;
            font-size: 13px;
            font-weight: 500;
            margin-top: 2px;
        }
        .disco-card-header .detalhes {
            font-size: 12px;
            color: #aaa;
            margin-top: 3px;
            display: flex;
            justify-content: center;
            gap: 12px;
        }
        .disco-card-header .detalhes .db {
            border-left: 1px solid #ddd;
            padding-left: 12px;
        }

        .cards {
            display: grid;
            grid-template-columns: repeat(5, 1fr);
            gap: 20px;
            margin-bottom: 30px;
        }
        .card {
            background: white;
            padding: 22px 15px;
            border-radius: 12px;
            box-shadow: 0 2px 12px rgba(0,0,0,0.08);
            text-align: center;
            transition: transform 0.2s ease, box-shadow 0.2s ease;
        }
        .card:hover {
            transform: translateY(-3px);
            box-shadow: 0 4px 20px rgba(0,0,0,0.12);
        }
        .card .numero {
            font-size: 30px;
            font-weight: 700;
            color: #667eea;
        }
        .card .label {
            color: #888;
            margin-top: 6px;
            font-size: 14px;
            font-weight: 500;
        }
        .card-verde .numero { color: #27ae60; }
        .card-vermelho .numero { color: #e74c3c; }
        .card-amarelo .numero { color: #f39c12; }

        .btn-consulta {
            display: inline-block;
            background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
            color: white;
            border: none;
            padding: 16px 48px;
            border-radius: 10px;
            font-size: 17px;
            font-weight: 600;
            cursor: pointer;
            text-decoration: none;
            transition: transform 0.2s ease, box-shadow 0.2s ease;
            box-shadow: 0 4px 15px rgba(102, 126, 234, 0.3);
            margin-top: 10px;
        }
        .btn-consulta:hover {
            transform: translateY(-2px);
            box-shadow: 0 6px 25px rgba(102, 126, 234, 0.4);
        }
        .actions { text-align: center; margin-top: 20px; }

        .footer-info {
            margin-top: 30px;
            padding: 15px 20px;
            background: white;
            border-radius: 12px;
            box-shadow: 0 2px 12px rgba(0,0,0,0.08);
            display: flex;
            justify-content: space-between;
            align-items: center;
            flex-wrap: wrap;
            gap: 10px;
            font-size: 13px;
            color: #888;
        }
        .footer-info .uptime-footer {
            color: #555;
        }
        .footer-info .uptime-footer strong {
            color: #27ae60;
        }
        .footer-info .version {
            color: #aaa;
        }

        @media (max-width: 768px) {
            .cards { grid-template-columns: 1fr 1fr; }
            .header-index { flex-direction: column; align-items: stretch; }
            .disco-card-header { align-self: stretch; }
            .footer-info { flex-direction: column; text-align: center; }
        }
        @media (max-width: 480px) {
            .cards { grid-template-columns: 1fr; }
            .disco-card-header .numero { font-size: 24px; }
        }
    </style>
</head>
<body>
    <div class="container">
        <div class="header-index">
            <div class="welcome">
                <h1>👋 Bem-vindo, <span class="user"><?php echo htmlspecialchars($_SESSION['nome_completo']); ?></span></h1>
                <p>Sistema de Consulta de Histórico IPv6 para atendimento à LGPD.</p>
                <div class="perfil">Perfil: <strong><?php echo htmlspecialchars($_SESSION['perfil']); ?></strong></div>
            </div>

            <div class="disco-card-header">
                <div class="numero">
                    <?php echo $disco_usado; ?> <span class="total">/ <?php echo $disco_total; ?></span>
                </div>
                <div class="barra">
                    <?php
                    $percentual = (int)str_replace('%', '', $disco_uso);
                    $cor = $percentual < 70 ? 'verde' : ($percentual < 85 ? 'amarelo' : 'vermelho');
                    ?>
                    <div class="barra-fill <?php echo $cor; ?>" style="width: <?php echo min($percentual, 100); ?>%;"></div>
                </div>
                <div class="label">💾 Uso de Disco</div>
                <div class="detalhes">
                    <span><?php echo $disco_uso; ?></span>
                    <span class="db">🗄️ <?php echo $tamanho_db; ?></span>
                </div>
            </div>
        </div>

        <div class="cards">
            <div class="card card-verde">
                <div class="numero"><?php echo $consultas_hoje; ?></div>
                <div class="label">📋 Consultas Hoje</div>
            </div>
            <div class="card card-vermelho">
                <div class="numero" id="total_logs"><?php echo number_format($total_logs); ?></div>
                <div class="label">📊 Registros Histórico IPv6</div>
            </div>
            <div class="card card-verde">
                <div class="numero"><?php echo number_format($ipv6_ativos); ?></div>
                <div class="label">🌐 Prefixos /56 Ativos</div>
            </div>
            <div class="card card-amarelo">
                <div class="numero"><?php echo number_format($total_clientes); ?></div>
                <div class="label">👥 Clientes Cadastrados</div>
            </div>
            <div class="card">
                <div class="numero"><?php echo date('d/m/Y'); ?></div>
                <div class="label">📅 Data Atual</div>
            </div>
        </div>

        <div class="actions">
            <a href="consultar.php" class="btn-consulta">🔍 Ir para Consultas</a>
        </div>

        <div class="footer-info">
            <div class="uptime-footer">
                🟢 <strong>Online:</strong>
                <span id="uptime_footer"><?php echo $uptime_info['uptime']; ?></span>
                <span style="color:#aaa;font-size:11px;">(boot: <?php echo $uptime_info['boot']; ?>)</span>
            </div>
            <div class="version">
                📡 WEBLINE TELECOM - LGPD IPv6 MIKROTIK v1.0
            </div>
        </div>
    </div>

    <script>
    (function() {
        var initialUptime = <?php echo intval(file_get_contents('/proc/uptime')); ?>;
        var startTime = Date.now() - (initialUptime * 1000);

        function formatUptime(seconds) {
            var days = Math.floor(seconds / 86400);
            seconds -= days * 86400;
            var hours = Math.floor(seconds / 3600);
            seconds -= hours * 3600;
            var minutes = Math.floor(seconds / 60);
            seconds -= minutes * 60;

            var result = '';
            if (days > 0) {
                result += days + 'd ';
            }
            result += String(hours).padStart(2, '0') + 'h ';
            result += String(minutes).padStart(2, '0') + 'm ';
            result += String(Math.floor(seconds)).padStart(2, '0') + 's';
            return result;
        }

        function updateUptime() {
            var now = Date.now();
            var uptimeSeconds = (now - startTime) / 1000;
            var formatted = formatUptime(uptimeSeconds);

            var displays = document.querySelectorAll('#uptime_display, #uptime_footer');
            displays.forEach(function(el) {
                if (el) el.textContent = formatted;
            });
        }

        setInterval(updateUptime, 1000);
        updateUptime();
    })();

    setTimeout(function() {
        location.reload();
    }, 5000);
    </script>
</body>
</html>
EOF

# 14.9 DASHBOARD.PHP
cat > /var/www/html/cgnat/dashboard.php << 'EOF'
<?php
require_once 'headers.php';
require_once 'auth.php';
verificarPermissao();
require_once 'functions.php';

$db = getDBConnection();

$stmt = $db->query("SELECT COUNT(*) FROM lgpd_audit WHERE DATE(data_consulta) = CURRENT_DATE");
$hoje = $stmt->fetchColumn();

$stmt = $db->query("SELECT COUNT(*) FROM lgpd_audit WHERE data_consulta > NOW() - INTERVAL '7 days'");
$semana = $stmt->fetchColumn();

$stmt = $db->query("SELECT COUNT(*) FROM lgpd_audit WHERE data_consulta > NOW() - INTERVAL '30 days'");
$mes = $stmt->fetchColumn();

$stmt = $db->query("SELECT COUNT(*) FROM historico_ipv6");
$total_logs = $stmt->fetchColumn();

$stmt = $db->query("SELECT COUNT(*) FROM clientes");
$total_clientes = $stmt->fetchColumn();

$disco_info = shell_exec("df -h / | grep -v Filesystem | awk '{print $2,$3,$4,$5}'");
$disco_parts = preg_split('/\s+/', trim($disco_info));
$disco_total = $disco_parts[0] ?? 'N/A';
$disco_usado = $disco_parts[1] ?? 'N/A';
$disco_livre = $disco_parts[2] ?? 'N/A';
$disco_uso = $disco_parts[3] ?? 'N/A';

try {
    $stmt = $db->query("SELECT pg_size_pretty(pg_database_size('cgnat_logs')) as tamanho");
    $result = $stmt->fetch(PDO::FETCH_ASSOC);
    $tamanho_db = $result['tamanho'] ?? 'N/A';
} catch (Exception $e) {
    $tamanho_db = 'N/A';
}

$stmt = $db->query("
    SELECT
        usuario,
        ip_consultado,
        porta_consultada,
        data_consulta,
        cliente_nome,
        ip_privado,
        ipv6_cliente,
        log_data_hora,
        log_acao,
        resultado_registros
    FROM lgpd_audit
    ORDER BY data_consulta DESC
    LIMIT 10
");
$ultimas = $stmt->fetchAll(PDO::FETCH_ASSOC);

include 'menu.php';
?>
<!DOCTYPE html>
<html>
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Dashboard CGNAT</title>
    <meta http-equiv="Cache-Control" content="no-cache, no-store, must-revalidate">
    <meta http-equiv="Pragma" content="no-cache">
    <meta http-equiv="Expires" content="0">
    <style>
        * { margin: 0; padding: 0; box-sizing: border-box; }
        body { font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif; background: #f5f5f5; padding: 20px; }
        .container { max-width: 1200px; margin: 0 auto; background: white; border-radius: 10px; padding: 30px; box-shadow: 0 2px 10px rgba(0,0,0,0.1); }

        .header-dashboard {
            display: flex;
            justify-content: space-between;
            align-items: center;
            margin-bottom: 30px;
            flex-wrap: wrap;
            gap: 10px;
        }
        .header-dashboard h1 {
            color: #333;
            margin: 0;
            font-size: 28px;
        }
        .disco-indicator {
            display: flex;
            align-items: center;
            gap: 8px;
            font-size: 13px;
            color: #888;
            background: #f8f9fa;
            padding: 5px 14px;
            border-radius: 20px;
            border: 1px solid #e9ecef;
        }
        .disco-indicator .barra-mini {
            width: 60px;
            height: 5px;
            background: #e9ecef;
            border-radius: 3px;
            overflow: hidden;
        }
        .disco-indicator .barra-mini-fill {
            height: 100%;
            border-radius: 3px;
            transition: width 0.3s;
        }
        .disco-indicator .barra-mini-fill.verde { background: #27ae60; }
        .disco-indicator .barra-mini-fill.amarelo { background: #f39c12; }
        .disco-indicator .barra-mini-fill.vermelho { background: #e74c3c; }
        .disco-indicator .uso { font-weight: 600; color: #555; }
        .disco-indicator .db { color: #bbb; font-size: 11px; border-left: 1px solid #eee; padding-left: 8px; }

        .row { display: grid; grid-template-columns: 1fr 1fr 1fr 1fr; gap: 20px; margin-bottom: 30px; }
        .card { background: #f8f9fa; padding: 20px; border-radius: 10px; text-align: center; }
        .card .numero { font-size: 32px; font-weight: bold; color: #667eea; }
        .card .label { color: #888; margin-top: 5px; font-size: 14px; }
        .card-verde .numero { color: #27ae60; }
        .card-vermelho .numero { color: #e74c3c; }
        .card-amarelo .numero { color: #f39c12; }

        table {
            width: 100%;
            border-collapse: collapse;
            margin-top: 15px;
            font-size: 14px;
        }
        th {
            background: #f8f9fa;
            padding: 12px;
            text-align: left;
            border-bottom: 2px solid #dee2e6;
            font-size: 14px;
            font-weight: 600;
        }
        td {
            padding: 10px;
            border-bottom: 1px solid #eee;
            font-size: 14px;
            vertical-align: middle;
        }
        .badge-info { background: #cce5ff; color: #004085; padding: 4px 12px; border-radius: 20px; font-size: 13px; font-weight: 600; display: inline-block; }
        .badge-success { background: #d4edda; color: #155724; padding: 4px 12px; border-radius: 20px; font-size: 13px; font-weight: 600; display: inline-block; }
        .badge-danger { background: #f8d7da; color: #721c24; padding: 4px 12px; border-radius: 20px; font-size: 13px; font-weight: 600; display: inline-block; }
        .badge-ipv6 { background: #d1ecf1; color: #0c5460; padding: 4px 12px; border-radius: 20px; font-size: 11px; font-weight: 600; display: inline-block; font-family: monospace; }
        .text-muted { color: #999; }
        .log-info { font-size: 14px; color: #888; white-space: nowrap; }

        @media (max-width: 768px) {
            .row { grid-template-columns: 1fr 1fr; }
            .header-dashboard { flex-direction: column; align-items: flex-start; }
            .disco-indicator { align-self: flex-start; }
            table { font-size: 12px; }
            th, td { padding: 6px; font-size: 12px; }
            .badge-info, .badge-success, .badge-danger { font-size: 11px; padding: 2px 8px; }
            .log-info { font-size: 12px; }
        }
    </style>
</head>
<body>
    <div class="container">
        <div class="header-dashboard">
            <h1>📊 Dashboard CGNAT</h1>
            <div class="disco-indicator">
                <span>💾</span>
                <span class="uso"><?php echo $disco_usado; ?></span>
                <span>/ <?php echo $disco_total; ?></span>
                <div class="barra-mini">
                    <?php
                    $percentual = (int)str_replace('%', '', $disco_uso);
                    $cor = $percentual < 70 ? 'verde' : ($percentual < 85 ? 'amarelo' : 'vermelho');
                    ?>
                    <div class="barra-mini-fill <?php echo $cor; ?>" style="width: <?php echo min($percentual, 100); ?>%;"></div>
                </div>
                <span style="font-size:11px;color:#888;"><?php echo $disco_uso; ?></span>
                <span class="db">DB: <?php echo $tamanho_db; ?></span>
            </div>
        </div>

        <div class="row">
            <div class="card card-verde"><div class="numero"><?php echo $hoje; ?></div><div class="label">Consultas Hoje</div></div>
            <div class="card card-amarelo"><div class="numero"><?php echo $semana; ?></div><div class="label">Consultas (7 dias)</div></div>
            <div class="card"><div class="numero"><?php echo $mes; ?></div><div class="label">Consultas (30 dias)</div></div>
            <div class="card card-vermelho"><div class="numero" id="total_logs"><?php echo number_format($total_logs); ?></div><div class="label">Total Logs CGNAT</div></div>
        </div>

        <div style="margin-top:30px;">
            <h3 style="font-size:18px;margin-bottom:15px;">📋 Últimas Consultas</h3>
            <div style="overflow-x:auto;">
                <table>
                    <thead>
                        <tr>
                            <th>Data</th>
                            <th>Usuário</th>
                            <th>IP</th>
                            <th>Cliente</th>
                            <th>IPv4</th>
                            <th>IPv6</th>
                            <th>Log Original</th>
                        </tr>
                    </thead>
                    <tbody>
                        <?php if ($ultimas): ?>
                            <?php foreach ($ultimas as $row): ?>
                            <tr>
                                <td style="white-space:nowrap;"><?php echo date('d/m/Y H:i', strtotime($row['data_consulta'])); ?></td>
                                <td><?php echo htmlspecialchars($row['usuario']); ?></td>
                                <td><strong><?php echo htmlspecialchars($row['ip_consultado'] ?? '-'); ?></strong></td>
                                <td>
                                    <?php if (!empty($row['cliente_nome'])): ?>
                                        <span class="badge-info"><?php echo htmlspecialchars($row['cliente_nome']); ?></span>
                                    <?php else: ?>
                                        <span class="text-muted">-</span>
                                    <?php endif; ?>
                                </td>
                                <td><?php echo htmlspecialchars($row['ip_privado'] ?? '-'); ?></td>
                                <td>
                                    <?php if (!empty($row['ipv6_cliente'])): ?>
                                        <span class="badge-ipv6"><?php echo htmlspecialchars($row['ipv6_cliente']); ?></span>
                                    <?php else: ?>
                                        <span class="text-muted">-</span>
                                    <?php endif; ?>
                                </td>
                                <td class="log-info">
                                    <?php if ($row['log_acao']): ?>
                                        <span class="badge <?php echo $row['log_acao'] == 'Created' ? 'badge-success' : 'badge-danger'; ?>">
                                            <?php echo $row['log_acao'] == 'Created' ? '📌 Criação' : '❌ Deleção'; ?>
                                        </span>
                                        <?php echo date('d/m/Y H:i', strtotime($row['log_data_hora'])); ?>
                                    <?php else: ?>
                                        <span class="text-muted">-</span>
                                    <?php endif; ?>
                                </td>
                            </tr>
                            <?php endforeach; ?>
                        <?php else: ?>
                            <tr><td colspan="7" style="text-align:center;color:#999;padding:20px;">Nenhuma consulta realizada</td></tr>
                        <?php endif; ?>
                    </tbody>
                </table>
            </div>
        </div>
    </div>

    <script>
    setTimeout(function() {
        location.reload();
    }, 15000);
    </script>
</body>
</html>
EOF

# 14.10 CONSULTAR.PHP
cat > /var/www/html/cgnat/consultar.php << 'EOF'
<?php
require_once 'headers.php';
require_once 'auth.php';
verificarPermissao();
require_once 'functions.php';

date_default_timezone_set('America/Recife');

$resultados = null;
$total = 0;
$mensagem = '';
$cliente_nome = '';
$ip_privado = '';
$ipv6_prefix = '';
$cliente_encontrado = false;
$cliente_login = '';

$data_atual = date('Y-m-d');

if ($_SERVER['REQUEST_METHOD'] === 'GET' && (isset($_GET['ipv6_busca']) || isset($_GET['cliente_busca']))) {
    $_POST['ipv6_busca'] = $_GET['ipv6_busca'] ?? '';
    $_POST['cliente_busca'] = $_GET['cliente_busca'] ?? '';
    $_POST['data_inicio'] = $_GET['data_inicio'] ?? $data_atual;
    $_POST['data_fim'] = $_GET['data_fim'] ?? $data_atual;
    $_POST['hora_inicio'] = $_GET['hora_inicio'] ?? '00:00';
    $_POST['hora_fim'] = $_GET['hora_fim'] ?? '23:59';
    $_POST['motivo'] = $_GET['motivo'] ?? 'Reabertura de consulta';
    $_POST['protocolo'] = $_GET['protocolo'] ?? '';
    $_SERVER['REQUEST_METHOD'] = 'POST';
}

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    $ipv6_busca = trim($_POST['ipv6_busca'] ?? '');
    $cliente_busca = trim($_POST['cliente_busca'] ?? '');
    $data_inicio = $_POST['data_inicio'] . ' ' . ($_POST['hora_inicio'] ?? '00:00:00');
    $data_fim = $_POST['data_fim'] . ' ' . ($_POST['hora_fim'] ?? '23:59:59');
    $motivo = $_POST['motivo'] ?? 'Consulta LGPD IPv6';
    $protocolo = $_POST['protocolo'] ?? '';

    if (empty($ipv6_busca) && empty($cliente_busca)) {
        $mensagem = '⚠️ Informe o Endereço/Prefixo IPv6 ou o Login/Nome do cliente.';
    } else {
        try {
            $db = getDBConnection();
            $ip_consultado = null;

            if (!empty($ipv6_busca)) {
                $ipv6_clean = preg_replace('/\/\d+$/', '', $ipv6_busca);
                $bin = @inet_pton($ipv6_clean);
                if ($bin !== false && strlen($bin) === 16) {
                    $bin_56 = substr($bin, 0, 7) . str_repeat("\x00", 9);
                    $ipv6_normalizado = inet_ntop($bin_56) . '/56';
                } else {
                    $ipv6_normalizado = $ipv6_clean . '/56';
                }
                $ip_consultado = $ipv6_normalizado;

                $sql = "
                    SELECT
                        h.login,
                        h.ipv6_prefix,
                        h.ipv6_address,
                        h.data_inicio,
                        h.data_fim,
                        h.ativo,
                        c.nome,
                        c.ip_privado
                    FROM historico_ipv6 h
                    LEFT JOIN clientes c ON h.login = c.login
                    WHERE h.ipv6_prefix::cidr = ?::cidr
                    AND h.data_inicio <= ?
                    AND (h.data_fim IS NULL OR h.data_fim >= ?)
                    ORDER BY h.data_inicio DESC
                ";

                $stmt = $db->prepare($sql);
                $stmt->execute([$ipv6_normalizado, $data_fim, $data_inicio]);
                $resultados = $stmt->fetchAll(PDO::FETCH_ASSOC);
                $total = count($resultados);

                if ($total > 0) {
                    $primeiro = $resultados[0];
                    $cliente_encontrado = true;
                    $cliente_login = $primeiro['login'] ?? '';
                    $cliente_nome = $primeiro['nome'] ?? $cliente_login;
                    $ip_privado = $primeiro['ip_privado'] ?? null;
                    $ipv6_prefix = $primeiro['ipv6_prefix'] ?? $ipv6_normalizado;

                    $mensagem = "✅ Cliente identificado por IPv6: <strong>" . htmlspecialchars($cliente_nome) . "</strong>";
                    $mensagem .= " | Login: <code>" . htmlspecialchars($cliente_login) . "</code>";
                    $mensagem .= " | Prefixo: <code>" . htmlspecialchars($ipv6_prefix) . "</code>";
                } else {
                    $cliente_encontrado = false;
                    $cliente_nome = 'NAO IDENTIFICADO - Sem registro IPv6 no período';
                    $ipv6_prefix = $ipv6_normalizado;
                    $mensagem = "⚠️ Nenhum cliente encontrado com o prefixo IPv6: <code>" . htmlspecialchars($ipv6_normalizado) . "</code> no período informado.";
                }
            } elseif (!empty($cliente_busca)) {
                $sql = "
                    SELECT
                        h.login,
                        h.ipv6_prefix,
                        h.ipv6_address,
                        h.data_inicio,
                        h.data_fim,
                        h.ativo,
                        c.nome,
                        c.ip_privado
                    FROM historico_ipv6 h
                    LEFT JOIN clientes c ON h.login = c.login
                    WHERE (LOWER(h.login) LIKE LOWER(?) OR LOWER(c.nome) LIKE LOWER(?))
                    AND h.data_inicio <= ?
                    AND (h.data_fim IS NULL OR h.data_fim >= ?)
                    ORDER BY h.data_inicio DESC
                    LIMIT 200
                ";
                $termo = '%' . $cliente_busca . '%';
                $stmt = $db->prepare($sql);
                $stmt->execute([$termo, $termo, $data_fim, $data_inicio]);
                $resultados = $stmt->fetchAll(PDO::FETCH_ASSOC);
                $total = count($resultados);

                if ($total > 0) {
                    $primeiro = $resultados[0];
                    $cliente_encontrado = true;
                    $cliente_login = $primeiro['login'] ?? '';
                    $cliente_nome = $primeiro['nome'] ?? $cliente_login;
                    $ip_privado = $primeiro['ip_privado'] ?? null;
                    $ipv6_prefix = $primeiro['ipv6_prefix'] ?? null;
                    $ip_consultado = $ipv6_prefix;
                    $mensagem = "✅ Encontrados {$total} registros de alocação IPv6 para <strong>" . htmlspecialchars($cliente_nome) . "</strong>.";
                } else {
                    $cliente_nome = 'NAO IDENTIFICADO';
                    $mensagem = "⚠️ Nenhum registro IPv6 encontrado para o cliente informado no período.";
                }
            }

            $ip_origem = !empty($_SERVER['REMOTE_ADDR']) ? $_SERVER['REMOTE_ADDR'] : null;
            $stmt = $db->prepare("
                INSERT INTO lgpd_audit (
                    usuario, ip_consultado, motivo, protocolo_judicial,
                    ip_privado, cliente_nome, ipv6_cliente,
                    resultado_registros, ip_origem_consulta, user_agent
                ) VALUES (?, ?::inet, ?, ?, ?::inet, ?, ?::inet, ?, ?::inet, ?)
            ");
            $stmt->execute([
                $_SESSION['usuario'],
                $ip_consultado,
                $motivo,
                $protocolo,
                $ip_privado ?: null,
                $cliente_nome ?: 'Nao identificado',
                $ipv6_prefix ?: null,
                $total,
                $ip_origem,
                $_SERVER['HTTP_USER_AGENT'] ?? null
            ]);

        } catch (Exception $e) {
            $mensagem = "❌ Erro: " . $e->getMessage();
        }
    }
}

include 'menu.php';
?>
<!DOCTYPE html>
<html>
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Consulta IPv6 - LGPD</title>
    <meta http-equiv="Cache-Control" content="no-cache, no-store, must-revalidate">
    <meta http-equiv="Pragma" content="no-cache">
    <meta http-equiv="Expires" content="0">
    <style>
        * { margin: 0; padding: 0; box-sizing: border-box; }
        body { font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif; background: #f5f5f5; padding: 20px; }
        .container { max-width: 1300px; margin: 0 auto; background: white; border-radius: 10px; padding: 30px; box-shadow: 0 2px 10px rgba(0,0,0,0.1); }
        h1 { color: #333; border-bottom: 3px solid #667eea; padding-bottom: 15px; margin-bottom: 25px; }
        .row { display: grid; grid-template-columns: 1fr 1fr; gap: 20px; }
        .form-group { margin-bottom: 20px; }
        label { display: block; font-weight: 600; margin-bottom: 5px; color: #555; }
        input { width: 100%; padding: 12px; border: 2px solid #e0e0e0; border-radius: 8px; font-size: 14px; }
        input:focus { border-color: #667eea; outline: none; }
        .btn { background: linear-gradient(135deg, #667eea 0%, #764ba2 100%); color: white; border: none; padding: 15px 40px; border-radius: 8px; font-size: 16px; font-weight: 600; cursor: pointer; }
        .btn:hover { opacity: 0.9; transform: translateY(-2px); }
        .btn-danger { background: linear-gradient(135deg, #f093fb 0%, #f5576c 100%); }
        .results { margin-top: 30px; border-top: 2px solid #eee; padding-top: 20px; overflow-x: auto; }
        table { width: 100%; border-collapse: collapse; font-size: 14px; }
        th { background: #f8f9fa; padding: 12px; text-align: left; border-bottom: 2px solid #dee2e6; white-space: nowrap; }
        td { padding: 10px; border-bottom: 1px solid #eee; vertical-align: middle; }
        tr:hover { background: #f8f9fa; }
        .badge { display: inline-block; padding: 3px 10px; border-radius: 20px; font-size: 12px; font-weight: 600; }
        .badge-success { background: #d4edda; color: #155724; }
        .badge-info { background: #cce5ff; color: #004085; }
        .badge-ipv6 { background: #d1ecf1; color: #0c5460; padding: 3px 10px; border-radius: 20px; font-size: 12px; font-weight: 600; display: inline-block; font-family: monospace; }
        .alert { padding: 15px; border-radius: 8px; margin-bottom: 20px; }
        .alert-success { background: #d4edda; color: #155724; border: 1px solid #c3e6cb; }
        .alert-danger { background: #f8d7da; color: #721c24; border: 1px solid #f5c6cb; }
        .alert-warning { background: #fff3cd; color: #856404; border: 1px solid #ffeeba; }
        .alert-info { background: #cce5ff; color: #004085; border: 1px solid #b8d4f0; }
        .client-info { background: linear-gradient(135deg, #e8f5e9 0%, #c8e6c9 100%); padding: 20px; border-radius: 12px; margin: 15px 0; border-left: 6px solid #2e7d32; }
        .client-info h3 { color: #1b5e20; margin: 0; font-size: 20px; }
        .client-info p { margin-top: 8px; color: #2e7d32; font-size: 15px; }
        .info-required { font-size: 12px; color: #888; margin-top: 5px; }
        .divisor { border-top: 2px dashed #dee2e6; margin: 20px 0; }
        @media (max-width: 768px) { .row { grid-template-columns: 1fr; } }
    </style>
</head>
<body>
    <div class="container">
        <h1>🌐 Consulta Histórico IPv6 - LGPD</h1>

        <?php if ($mensagem): ?>
        <div class="alert alert-<?php echo strpos($mensagem, 'Nenhum') !== false ? 'warning' : (strpos($mensagem, 'Erro') !== false ? 'danger' : (strpos($mensagem, 'identificado') !== false || strpos($mensagem, 'Encontrados') !== false ? 'success' : 'info')); ?>">
            <?php echo $mensagem; ?>
        </div>
        <?php endif; ?>

        <?php if ($cliente_encontrado): ?>
        <div class="client-info">
            <h3>👤 Cliente Identificado</h3>
            <p>
                <strong><?php echo htmlspecialchars($cliente_nome); ?></strong>
                <?php if ($cliente_login): ?> | 🔑 Login: <strong><?php echo htmlspecialchars($cliente_login); ?></strong><?php endif; ?>
                <?php if ($ip_privado): ?> | 📡 IPv4 Local: <strong><?php echo htmlspecialchars($ip_privado); ?></strong><?php endif; ?>
                <?php if ($ipv6_prefix): ?> | 🌐 Prefixo: <strong><?php echo htmlspecialchars($ipv6_prefix); ?></strong><?php endif; ?>
            </p>
        </div>
        <?php endif; ?>

        <form method="POST" id="formConsulta">
            <div class="row">
                <div class="form-group">
                    <label>Endereço ou Prefixo IPv6</label>
                    <input type="text" name="ipv6_busca" id="ipv6_busca" placeholder="Ex: 2804:3b80:5000:cd00:31d2:16c0:eaa4:1266" value="<?php echo htmlspecialchars($_POST['ipv6_busca'] ?? ''); ?>">
                    <div class="info-required">Converte automaticamente /128 para o bloco /56 delegado</div>
                </div>
                <div class="form-group">
                    <label>Ou Buscar por Login / Nome do Cliente</label>
                    <input type="text" name="cliente_busca" id="cliente_busca" placeholder="Ex: joaosilva@weblinetelecom" value="<?php echo htmlspecialchars($_POST['cliente_busca'] ?? ''); ?>">
                    <div class="info-required">Opcional se não informar IPv6</div>
                </div>
            </div>

            <div class="divisor"></div>

            <div class="row">
                <div class="form-group">
                    <label>Data Início</label>
                    <input type="date" name="data_inicio" id="data_inicio" value="<?php echo htmlspecialchars($_POST['data_inicio'] ?? $data_atual); ?>">
                </div>
                <div class="form-group">
                    <label>Data Fim</label>
                    <input type="date" name="data_fim" id="data_fim" value="<?php echo htmlspecialchars($_POST['data_fim'] ?? $data_atual); ?>">
                </div>
            </div>
            <div class="row">
                <div class="form-group">
                    <label>Hora Início</label>
                    <input type="time" name="hora_inicio" id="hora_inicio" value="<?php echo htmlspecialchars($_POST['hora_inicio'] ?? '00:00'); ?>">
                </div>
                <div class="form-group">
                    <label>Hora Fim</label>
                    <input type="time" name="hora_fim" id="hora_fim" value="<?php echo htmlspecialchars($_POST['hora_fim'] ?? '23:59'); ?>">
                </div>
            </div>

            <div class="divisor"></div>

            <div class="row">
                <div class="form-group">
                    <label>Motivo da Consulta</label>
                    <input type="text" name="motivo" id="motivo" value="<?php echo htmlspecialchars($_POST['motivo'] ?? 'Consulta LGPD IPv6'); ?>">
                </div>
                <div class="form-group">
                    <label>Protocolo Judicial</label>
                    <input type="text" name="protocolo" id="protocolo" placeholder="Número do processo (opcional)" value="<?php echo htmlspecialchars($_POST['protocolo'] ?? ''); ?>">
                </div>
            </div>

            <div style="display:flex;gap:10px;margin-top:10px;">
                <button type="submit" class="btn">🔍 Consultar</button>
                <button type="button" class="btn btn-danger" onclick="limparFormulario()">↺ Limpar</button>
            </div>
        </form>

        <?php if ($resultados && $total > 0): ?>
        <div class="results">
            <h3>📋 Histórico de Alocação IPv6 (<?php echo $total; ?> registros)</h3>
            <table>
                <thead>
                    <tr>
                        <th>Início da Alocação</th>
                        <th>Fim da Alocação</th>
                        <th>Status</th>
                        <th>Cliente</th>
                        <th>Login PPPoE</th>
                        <th>Prefixo IPv6 (/56)</th>
                        <th>IPv4 Local</th>
                    </tr>
                </thead>
                <tbody>
                    <?php foreach ($resultados as $row): ?>
                    <tr>
                        <td><?php echo date('d/m/Y H:i:s', strtotime($row['data_inicio'])); ?></td>
                        <td><?php echo $row['data_fim'] ? date('d/m/Y H:i:s', strtotime($row['data_fim'])) : 'Em uso atual'; ?></td>
                        <td><span class="badge <?php echo $row['ativo'] ? 'badge-success' : 'badge-info'; ?>"><?php echo $row['ativo'] ? '🟢 Ativo' : '⚪ Encerrado'; ?></span></td>
                        <td><strong><?php echo htmlspecialchars($row['nome'] ?? '-'); ?></strong></td>
                        <td><code><?php echo htmlspecialchars($row['login']); ?></code></td>
                        <td><span class="badge-ipv6"><?php echo htmlspecialchars($row['ipv6_prefix']); ?></span></td>
                        <td><?php echo htmlspecialchars($row['ip_privado'] ?? '-'); ?></td>
                    </tr>
                    <?php endforeach; ?>
                </tbody>
            </table>
        </div>
        <?php endif; ?>
    </div>

    <script>
    function limparFormulario() {
        var dataAtual = '<?php echo date("Y-m-d"); ?>';
        document.getElementById('ipv6_busca').value = '';
        document.getElementById('cliente_busca').value = '';
        document.getElementById('protocolo').value = '';
        document.getElementById('data_inicio').value = dataAtual;
        document.getElementById('data_fim').value = dataAtual;
        document.getElementById('hora_inicio').value = '00:00';
        document.getElementById('hora_fim').value = '23:59';
        document.getElementById('motivo').value = 'Consulta LGPD IPv6';
    }
    </script>
</body>
</html>
EOF

# 14.11 RELATORIOS.PHP
cat > /var/www/html/cgnat/relatorios.php << 'EOF'
<?php
require_once 'auth.php';
verificarPermissao('juridico');
require_once 'functions.php';

$db = getDBConnection();

$data_inicio = $_GET['data_inicio'] ?? date('Y-m-01');
$data_fim = $_GET['data_fim'] ?? date('Y-m-d');

try {
    $stmt = $db->prepare("SELECT COUNT(*) as total, COUNT(DISTINCT usuario) as usuarios, COUNT(DISTINCT ip_consultado) as ips_consultados, MIN(data_consulta) as primeira, MAX(data_consulta) as ultima FROM lgpd_audit WHERE DATE(data_consulta) BETWEEN ? AND ?");
    $stmt->execute([$data_inicio, $data_fim]);
    $resumo = $stmt->fetch(PDO::FETCH_ASSOC);

    $stmt = $db->prepare("SELECT usuario, COUNT(*) as total, COUNT(DISTINCT ip_consultado) as ips FROM lgpd_audit WHERE DATE(data_consulta) BETWEEN ? AND ? GROUP BY usuario ORDER BY total DESC");
    $stmt->execute([$data_inicio, $data_fim]);
    $por_usuario = $stmt->fetchAll(PDO::FETCH_ASSOC);

    $stmt = $db->prepare("
        SELECT
            a.id,
            a.usuario,
            a.ip_consultado,
            a.porta_consultada,
            a.motivo,
            a.protocolo_judicial,
            a.data_consulta,
            a.cliente_nome,
            a.ip_privado,
            a.ipv6_cliente
        FROM lgpd_audit a
        WHERE DATE(a.data_consulta) BETWEEN ? AND ?
        ORDER BY a.data_consulta DESC
        LIMIT 50
    ");
    $stmt->execute([$data_inicio, $data_fim]);
    $ultimas = $stmt->fetchAll(PDO::FETCH_ASSOC);
} catch (Exception $e) {
    $mensagem_erro = "Erro ao carregar dados: " . $e->getMessage();
}

include 'menu.php';
?>
<!DOCTYPE html>
<html>
<head>
    <meta charset="UTF-8"><meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Relatórios LGPD</title>
    <style>
        * { margin: 0; padding: 0; box-sizing: border-box; }
        body { font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif; background: #f5f5f5; padding: 20px; }
        .container { max-width: 1200px; margin: 0 auto; background: white; border-radius: 10px; padding: 30px; box-shadow: 0 2px 10px rgba(0,0,0,0.1); }
        h1 { color: #333; margin-bottom: 20px; }
        .row { display: grid; grid-template-columns: 1fr 1fr 1fr 1fr; gap: 20px; margin-bottom: 30px; }
        .card { background: #f8f9fa; padding: 15px; border-radius: 8px; text-align: center; }
        .card .numero { font-size: 28px; font-weight: bold; color: #667eea; }
        .card .label { font-size: 14px; color: #888; margin-top: 5px; }
        .filtros { display: flex; gap: 20px; align-items: flex-end; margin-bottom: 20px; flex-wrap: wrap; }
        .filtros input { padding: 8px; border: 1px solid #ddd; border-radius: 5px; }
        .btn { padding: 8px 20px; background: #667eea; color: white; border: none; border-radius: 5px; cursor: pointer; }
        .btn-sm { padding: 4px 12px; font-size: 12px; background: #27ae60; color: white; border: none; border-radius: 4px; cursor: pointer; text-decoration: none; display: inline-block; }
        .btn-sm:hover { opacity: 0.8; }
        table { width: 100%; border-collapse: collapse; margin-top: 20px; font-size: 14px; }
        th { background: #f8f9fa; padding: 10px; text-align: left; border-bottom: 2px solid #dee2e6; }
        td { padding: 8px; border-bottom: 1px solid #eee; }
        tr:hover { background: #f8f9fa; }
        .alert { padding: 12px; border-radius: 8px; margin-bottom: 20px; background: #f8d7da; color: #721c24; border: 1px solid #f5c6cb; }
        .badge-info { background: #cce5ff; color: #004085; padding: 2px 8px; border-radius: 20px; font-size: 12px; font-weight: 600; display: inline-block; }
        .badge-ipv6 { background: #d1ecf1; color: #0c5460; padding: 2px 8px; border-radius: 20px; font-size: 11px; font-weight: 600; display: inline-block; font-family: monospace; }
        .text-muted { color: #999; }
        @media (max-width: 768px) { .row { grid-template-columns: 1fr 1fr; } table { font-size: 12px; } }
    </style>
</head>
<body>
    <div class="container">
        <h1>📊 Relatórios LGPD</h1>
        <?php if (isset($mensagem_erro)): ?><div class="alert">❌ <?php echo $mensagem_erro; ?></div><?php endif; ?>

        <form class="filtros" method="GET">
            <div><label>Data Início</label><input type="date" name="data_inicio" value="<?php echo $data_inicio; ?>"></div>
            <div><label>Data Fim</label><input type="date" name="data_fim" value="<?php echo $data_fim; ?>"></div>
            <div><button type="submit" class="btn">Filtrar</button></div>
        </form>

        <div class="row">
            <div class="card"><div class="numero"><?php echo $resumo['total'] ?? 0; ?></div><div class="label">Total Consultas</div></div>
            <div class="card"><div class="numero"><?php echo $resumo['usuarios'] ?? 0; ?></div><div class="label">Usuários</div></div>
            <div class="card"><div class="numero"><?php echo $resumo['ips_consultados'] ?? 0; ?></div><div class="label">IPs Consultados</div></div>
            <div class="card"><div class="numero"><?php echo $resumo['primeira'] ? date('d/m/Y', strtotime($resumo['primeira'])) : '-'; ?></div><div class="label">Primeira</div></div>
        </div>

        <h3>👤 Consultas por Usuário</h3>
        <table>
            <thead><tr><th>Usuário</th><th>Total</th><th>IPs</th></tr></thead>
            <tbody>
                <?php if ($por_usuario): foreach ($por_usuario as $row): ?>
                <tr><td><?php echo htmlspecialchars($row['usuario']); ?></td><td><?php echo $row['total']; ?></td><td><?php echo $row['ips']; ?></td></tr>
                <?php endforeach; else: ?>
                <tr><td colspan="3" style="text-align:center;color:#999;">Nenhuma consulta</td></tr>
                <?php endif; ?>
            </tbody>
        </table>

        <h3 style="margin-top:30px;">📋 Últimas Consultas</h3>
        <table>
            <thead>
                <tr>
                    <th>Data</th>
                    <th>Usuário</th>
                    <th>IP</th>
                    <th>Cliente</th>
                    <th>IPv4</th>
                    <th>IPv6</th>
                    <th>Motivo</th>
                </tr>
            </thead>
            <tbody>
                <?php if ($ultimas): foreach ($ultimas as $row): ?>
                <tr>
                    <td><?php echo date('d/m/Y H:i', strtotime($row['data_consulta'])); ?></td>
                    <td><?php echo htmlspecialchars($row['usuario']); ?></td>
                    <td><strong><?php echo htmlspecialchars($row['ip_consultado'] ?? '-'); ?></strong></td>
                    <td>
                        <?php if (!empty($row['cliente_nome'])): ?>
                            <span class="badge-info"><?php echo htmlspecialchars($row['cliente_nome']); ?></span>
                        <?php else: ?>
                            <span class="text-muted">-</span>
                        <?php endif; ?>
                    </td>
                    <td><?php echo htmlspecialchars($row['ip_privado'] ?? '-'); ?></td>
                    <td>
                        <?php if (!empty($row['ipv6_cliente'])): ?>
                            <span class="badge-ipv6"><?php echo htmlspecialchars($row['ipv6_cliente']); ?></span>
                        <?php else: ?>
                            <span class="text-muted">-</span>
                        <?php endif; ?>
                    </td>
                    <td><?php echo htmlspecialchars($row['motivo']); ?></td>
                </tr>
                <?php endforeach; else: ?>
                <tr><td colspan="7" style="text-align:center;color:#999;">Nenhuma consulta</td></tr>
                <?php endif; ?>
            </tbody>
        </table>
    </div>
</body>
</html>
EOF

# 14.12 ADMIN.PHP
cat > /var/www/html/cgnat/admin.php << 'EOF'
<?php
require_once 'auth.php';
verificarPermissao('admin');
require_once 'functions.php';

$db = getDBConnection();
$mensagem = ''; $mensagem_tipo = '';

if ($_SERVER['REQUEST_METHOD'] === 'POST') {
    if (isset($_POST['acao'])) {
        try {
            switch ($_POST['acao']) {
                case 'novo_usuario':
                    $usuario = $_POST['usuario'] ?? ''; $senha = $_POST['senha'] ?? ''; $nome = $_POST['nome_completo'] ?? ''; $perfil = $_POST['perfil'] ?? 'operador';
                    if ($usuario && $senha) { $hash = password_hash($senha, PASSWORD_DEFAULT); $stmt = $db->prepare("INSERT INTO usuarios (usuario, senha_hash, nome_completo, perfil) VALUES (?, ?, ?, ?)"); $stmt->execute([$usuario, $hash, $nome, $perfil]); $mensagem = "✅ Usuário criado!"; $mensagem_tipo = 'success'; }
                    break;
                case 'alterar_senha':
                    $id = $_POST['id'] ?? 0; $nova_senha = $_POST['nova_senha'] ?? ''; $confirmar = $_POST['confirmar_senha'] ?? '';
                    if ($id && $nova_senha && $confirmar) {
                        if ($nova_senha !== $confirmar) { $mensagem = "❌ Senhas não coincidem!"; $mensagem_tipo = 'danger'; }
                        elseif (strlen($nova_senha) < 6) { $mensagem = "❌ Mínimo 6 caracteres."; $mensagem_tipo = 'danger'; }
                        else { $hash = password_hash($nova_senha, PASSWORD_DEFAULT); $stmt = $db->prepare("UPDATE usuarios SET senha_hash = ? WHERE id = ?"); $stmt->execute([$hash, $id]); $mensagem = "✅ Senha alterada!"; $mensagem_tipo = 'success'; }
                    } else { $mensagem = "❌ Preencha todos os campos."; $mensagem_tipo = 'danger'; }
                    break;
                case 'desativar_usuario':
                    $id = $_POST['id'] ?? 0;
                    if ($id == $_SESSION['user_id']) { $mensagem = "❌ Não pode desativar a si mesmo!"; $mensagem_tipo = 'danger'; }
                    else { $stmt = $db->prepare("UPDATE usuarios SET ativo = false WHERE id = ?"); $stmt->execute([$id]); $mensagem = "✅ Desativado!"; $mensagem_tipo = 'success'; }
                    break;
                case 'excluir_usuario':
                    $id = (int)($_POST['id'] ?? 0);
                    if ($id <= 0 || $id == $_SESSION['user_id']) { $mensagem = "❌ Operação não permitida!"; $mensagem_tipo = 'danger'; }
                    else {
                        $sc = $db->prepare("SELECT usuario FROM usuarios WHERE id = ?"); $sc->execute([$id]);
                        if ($sc->fetchColumn() === 'admin') { $mensagem = "❌ Usuário admin protegido!"; $mensagem_tipo = 'danger'; }
                        else { $stmt = $db->prepare("DELETE FROM usuarios WHERE id = ?"); $stmt->execute([$id]); $mensagem = "✅ Usuário excluído!"; $mensagem_tipo = 'success'; }
                    }
                    break;
                case 'ativar_usuario':
                    $id = $_POST['id'] ?? 0;
                    $stmt = $db->prepare("UPDATE usuarios SET ativo = true WHERE id = ?"); $stmt->execute([$id]); $mensagem = "✅ Ativado!"; $mensagem_tipo = 'success';
                    break;
            }
        } catch (Exception $e) { $mensagem = "❌ Erro: " . $e->getMessage(); $mensagem_tipo = 'danger'; }
    }
}

try {
    $stmt = $db->query("SELECT id, usuario, nome_completo, perfil, ativo, ultimo_acesso FROM usuarios ORDER BY id");
    $usuarios = $stmt->fetchAll(PDO::FETCH_ASSOC);
    $stmt = $db->query("SELECT COUNT(*) FROM lgpd_audit"); $total_consultas = $stmt->fetchColumn();
    $stmt = $db->query("SELECT COUNT(*) FROM historico_ipv6"); $total_logs = $stmt->fetchColumn();
    $stmt = $db->query("SELECT COUNT(*) FROM clientes"); $total_clientes = $stmt->fetchColumn();
} catch (Exception $e) { $mensagem = "❌ Erro: " . $e->getMessage(); $mensagem_tipo = 'danger'; $usuarios = []; $total_consultas = 0; $total_logs = 0; $total_clientes = 0; }

include 'menu.php';
?>
<!DOCTYPE html>
<html>
<head>
    <meta charset="UTF-8"><meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Admin CGNAT</title>
    <style>
        * { margin: 0; padding: 0; box-sizing: border-box; }
        body { font-family: 'Segoe UI', Tahoma, Geneva, Verdana, sans-serif; background: #f5f5f5; padding: 20px; }
        .container { max-width: 1200px; margin: 0 auto; background: white; border-radius: 10px; padding: 30px; box-shadow: 0 2px 10px rgba(0,0,0,0.1); }
        h1 { color: #333; margin-bottom: 20px; }
        .row { display: grid; grid-template-columns: 1fr 1fr 1fr; gap: 20px; margin-bottom: 30px; }
        .card { background: #f8f9fa; padding: 15px; border-radius: 8px; text-align: center; }
        .card .numero { font-size: 28px; font-weight: bold; color: #667eea; }
        .card .label { font-size: 14px; color: #888; margin-top: 5px; }
        table { width: 100%; border-collapse: collapse; margin-top: 20px; }
        th { background: #f8f9fa; padding: 12px; text-align: left; border-bottom: 2px solid #dee2e6; }
        td { padding: 10px; border-bottom: 1px solid #eee; vertical-align: middle; }
        .btn { padding: 6px 12px; border: none; border-radius: 5px; cursor: pointer; font-size: 13px; margin: 2px; display: inline-block; }
        .btn-success { background: #27ae60; color: white; }
        .btn-danger { background: #e74c3c; color: white; }
        .btn-primary { background: #667eea; color: white; }
        .btn-warning { background: #f39c12; color: white; }
        .btn-sm { padding: 4px 8px; font-size: 12px; }
        .form-group { margin-bottom: 15px; }
        .form-group label { display: block; font-weight: 600; margin-bottom: 5px; }
        .form-group input, .form-group select { width: 100%; padding: 8px; border: 1px solid #ddd; border-radius: 5px; }
        .row-form { display: grid; grid-template-columns: 1fr 1fr 1fr; gap: 20px; }
        .alert { padding: 12px; border-radius: 8px; margin-bottom: 20px; }
        .alert-success { background: #d4edda; color: #155724; border: 1px solid #c3e6cb; }
        .alert-danger { background: #f8d7da; color: #721c24; border: 1px solid #f5c6cb; }
        .badge { display: inline-block; padding: 3px 10px; border-radius: 20px; font-size: 12px; font-weight: 600; }
        .badge-success { background: #d4edda; color: #155724; }
        .badge-danger { background: #f8d7da; color: #721c24; }
        .badge-warning { background: #fff3cd; color: #856404; }
        .badge-info { background: #cce5ff; color: #004085; }
        .modal { display: none; position: fixed; z-index: 1000; left: 0; top: 0; width: 100%; height: 100%; background-color: rgba(0,0,0,0.5); justify-content: center; align-items: center; }
        .modal-content { background: white; padding: 30px; border-radius: 10px; max-width: 400px; width: 90%; box-shadow: 0 4px 20px rgba(0,0,0,0.3); }
        .modal-content h3 { margin-bottom: 20px; }
        .modal-content .form-group { margin-bottom: 15px; }
        .modal-content .btn { width: 100%; }
        .modal-close { float: right; background: none; border: none; font-size: 24px; cursor: pointer; color: #888; }
        .modal-close:hover { color: #333; }
        @media (max-width: 768px) { .row { grid-template-columns: 1fr; } .row-form { grid-template-columns: 1fr; } }
    </style>
</head>
<body>
    <div class="container">
        <h1>⚙️ Administração</h1>
        <?php if ($mensagem): ?>
        <div class="alert alert-<?php echo $mensagem_tipo == 'danger' ? 'danger' : 'success'; ?>"><?php echo $mensagem; ?></div>
        <?php endif; ?>
        <div class="row">
            <div class="card"><div class="numero"><?php echo count($usuarios); ?></div><div class="label">Usuários</div></div>
            <div class="card"><div class="numero"><?php echo number_format($total_logs); ?></div><div class="label">Logs CGNAT</div></div>
            <div class="card"><div class="numero"><?php echo number_format($total_clientes); ?></div><div class="label">Clientes</div></div>
        </div>
        <h3>👤 Usuários</h3>
        <table>
            <thead><tr><th>Usuário</th><th>Nome</th><th>Perfil</th><th>Status</th><th>Último Acesso</th><th>Ações</th></tr></thead>
            <tbody>
                <?php if ($usuarios): foreach ($usuarios as $user): $is_admin = ($user['usuario'] == 'admin'); ?>
                <tr>
                    <td><?php echo htmlspecialchars($user['usuario']); if ($is_admin): ?><span class="badge" style="background:#8e44ad;color:white;">👑</span><?php endif; ?></td>
                    <td><?php echo htmlspecialchars($user['nome_completo'] ?? '-'); ?></td>
                    <td><span class="badge <?php echo $user['perfil'] == 'admin' ? 'badge-danger' : ($user['perfil'] == 'juridico' ? 'badge-warning' : 'badge-info'); ?>"><?php echo $user['perfil']; ?></span></td>
                    <td><span class="badge <?php echo $user['ativo'] ? 'badge-success' : 'badge-danger'; ?>"><?php echo $user['ativo'] ? 'Ativo' : 'Inativo'; ?></span></td>
                    <td><?php echo $user['ultimo_acesso'] ? date('d/m/Y H:i', strtotime($user['ultimo_acesso'])) : 'Nunca'; ?></td>
                    <td>
                        <?php if (!$is_admin): ?>
                            <?php if ($user['ativo']): ?>
                            <form method="POST" style="display:inline;"><input type="hidden" name="acao" value="desativar_usuario"><input type="hidden" name="id" value="<?php echo $user['id']; ?>"><button type="submit" class="btn btn-danger btn-sm">Desativar</button></form>
                            <?php else: ?>
                            <form method="POST" style="display:inline;"><input type="hidden" name="acao" value="ativar_usuario"><input type="hidden" name="id" value="<?php echo $user['id']; ?>"><button type="submit" class="btn btn-success btn-sm">Ativar</button></form>
                            <?php endif; ?>
                        <?php else: ?><span style="color:#888;font-size:12px;">Protegido</span><?php endif; ?>
                        <button class="btn btn-warning btn-sm" onclick="abrirModalAlterarSenha(<?php echo $user['id']; ?>, '<?php echo htmlspecialchars($user['usuario']); ?>')">🔑 Senha</button><?php if (!$is_admin && $user['id'] != $_SESSION['user_id']): ?> <form method="POST" style="display:inline;" onsubmit="return confirm('Excluir usuário permanentemente?');"><input type="hidden" name="acao" value="excluir_usuario"><input type="hidden" name="id" value="<?php echo $user['id']; ?>"><button type="submit" class="btn btn-danger btn-sm">🗑️ Excluir</button></form><?php endif; ?>
                    </td>
                </tr>
                <?php endforeach; else: ?>
                <tr><td colspan="6" style="text-align:center;color:#999;">Nenhum usuário</td></tr>
                <?php endif; ?>
            </tbody>
        </table>
        <h3 style="margin-top:30px;">➕ Criar Usuário</h3>
        <form method="POST"><input type="hidden" name="acao" value="novo_usuario">
            <div class="row-form">
                <div class="form-group"><label>Usuário *</label><input type="text" name="usuario" required></div>
                <div class="form-group"><label>Senha *</label><input type="text" name="senha" required></div>
                <div class="form-group"><label>Nome</label><input type="text" name="nome_completo"></div>
            </div>
            <div class="form-group" style="max-width:300px;"><label>Perfil</label><select name="perfil"><option value="operador">Operador</option><option value="juridico">Jurídico</option><option value="admin">Administrador</option></select></div>
            <button type="submit" class="btn btn-primary">Criar</button>
        </form>
    </div>
    <div id="modalSenha" class="modal">
        <div class="modal-content">
            <button class="modal-close" onclick="fecharModal()">&times;</button>
            <h3>🔑 Alterar Senha</h3>
            <form method="POST" id="formSenha" onsubmit="return validarSenha()">
                <input type="hidden" name="acao" value="alterar_senha"><input type="hidden" name="id" id="usuario_id">
                <div class="form-group"><label>Usuário</label><input type="text" id="usuario_nome" disabled style="background:#f0f0f0;"></div>
                <div class="form-group"><label>Nova Senha</label><input type="password" name="nova_senha" id="nova_senha" required minlength="6" placeholder="Mínimo 6 caracteres"></div>
                <div class="form-group"><label>Confirmar</label><input type="password" name="confirmar_senha" id="confirmar_senha" required></div>
                <button type="submit" class="btn btn-primary">Salvar</button>
            </form>
        </div>
    </div>
    <script>
        function abrirModalAlterarSenha(id, usuario) {
            document.getElementById('modalSenha').style.display = 'flex';
            document.getElementById('usuario_id').value = id;
            document.getElementById('usuario_nome').value = usuario;
            document.getElementById('nova_senha').value = '';
            document.getElementById('confirmar_senha').value = '';
        }
        function fecharModal() { document.getElementById('modalSenha').style.display = 'none'; }
        function validarSenha() {
            var nova = document.getElementById('nova_senha').value;
            var confirmar = document.getElementById('confirmar_senha').value;
            if (nova.length < 6) { alert('Mínimo 6 caracteres.'); return false; }
            if (nova !== confirmar) { alert('Senhas não coincidem.'); return false; }
            return confirm('Alterar senha?');
        }
        window.onclick = function(event) { if (event.target == document.getElementById('modalSenha')) fecharModal(); }
    </script>
</body>
</html>
EOF

print_success "TODOS os arquivos PHP criados com sucesso!"

# ============================================================
# BLOCO 15 — CONFIGURANDO APACHE (VHOST)
# ============================================================
print_header "15. CONFIGURANDO APACHE"

a2enmod rewrite headers 2>/dev/null || true

cat > /etc/apache2/sites-available/cgnat.conf << 'EOF'
<VirtualHost *:80>
    ServerName cgnat.local
    DocumentRoot /var/www/html

    <Directory /var/www/html/cgnat>
        Options -Indexes +FollowSymLinks
        AllowOverride All
        Require all granted
    </Directory>

    <Files "config.php">
        Require all denied
    </Files>

    ErrorLog ${APACHE_LOG_DIR}/cgnat_error.log
    CustomLog ${APACHE_LOG_DIR}/cgnat_access.log combined
</VirtualHost>
EOF

mv /var/www/html/index.html /var/www/html/index2.html 2>/dev/null || true

cat > /var/www/html/index.php << 'EOF'
<?php
header('Location: /cgnat/login.php');
exit;
?>
EOF

chown -R www-data:www-data /var/www/html/
chmod 644 /var/www/html/index.php

a2dissite 000-default.conf 2>/dev/null || true
a2ensite cgnat.conf 2>/dev/null || true

PHP_INI=$(php -i 2>/dev/null | grep "Loaded Configuration File" | awk '{print $5}')
if [ -n "$PHP_INI" ] && [ -f "$PHP_INI" ]; then
    sed -i "s|^;date.timezone =.*|date.timezone = ${TIMEZONE}|" "$PHP_INI" 2>/dev/null || true
    sed -i "s|^date.timezone =.*|date.timezone = ${TIMEZONE}|" "$PHP_INI" 2>/dev/null || true
fi

if apache2ctl configtest 2>/dev/null; then
    systemctl restart apache2
    systemctl enable apache2
    print_success "Apache configurado e reiniciado"
else
    print_warning "⚠️ Configuração do Apache com problemas - verifique: apache2ctl configtest"
fi

# ============================================================
# BLOCO 16 — CONFIGURANDO CRONJOBS
# ============================================================
print_header "16. CONFIGURANDO CRONJOBS"

cat > /tmp/crontab_cgnat << 'EOF'
* * * * * /usr/bin/flock -n /var/run/sync_ipv6.lock /usr/local/bin/sync_ipv6_mikrotik.sh >> /var/log/cgnat/sync_ipv6.log 2>&1
*/2 * * * * /usr/bin/flock -n /var/run/sync_mkauth.lock /usr/local/bin/sync_mkauth.sh >> /var/log/cgnat/sync_mkauth.log 2>&1
0 2 * * * /usr/local/bin/backup_cgnat.sh >> /var/log/cgnat/backup.log 2>&1
0 8 * * * /usr/local/bin/monitor_disco.sh >> /var/log/cgnat/disco.log 2>&1
0 */6 * * * /usr/local/bin/check_space.sh
0 8 * * * /usr/local/bin/check_space.sh --resumo
EOF

crontab /tmp/crontab_cgnat 2>/dev/null || true
rm /tmp/crontab_cgnat

print_success "Cronjobs configurados"

# ============================================================
# BLOCO 17 — CRIANDO SCRIPTS ÚTEIS
# ============================================================
print_header "17. CRIANDO SCRIPTS ÚTEIS"

cd /tmp && sudo -u postgres psql -d cgnat_logs << 'EOF' 2>/dev/null
CREATE USER backup_user WITH PASSWORD 'Backup@2026' SUPERUSER;
GRANT ALL PRIVILEGES ON DATABASE cgnat_logs TO backup_user;
EOF

# 17.1 Script de backup
cat > /usr/local/bin/backup_cgnat.sh << 'EOF'
#!/bin/bash
BACKUP_DIR="/backup/cgnat"
DATE=$(date +%Y%m%d_%H%M%S)
LOG_FILE="/var/log/cgnat/backup.log"

DB_NAME="cgnat_logs"
DB_USER="backup_user"
DB_PASS="Backup@2026"

log() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') - $1" >> $LOG_FILE
}

log "========================================"
log "Iniciando backup completo do banco IPv6..."

mkdir -p "$BACKUP_DIR"
chown -R postgres:postgres "$BACKUP_DIR" && chmod -R 755 "$BACKUP_DIR"

export PGPASSWORD="$DB_PASS"

ARQ_BACKUP="$BACKUP_DIR/ipv6_logs_${DATE}.dump"
/usr/bin/pg_dump -h localhost -U $DB_USER -d $DB_NAME -Fc -Z 6 -f "$ARQ_BACKUP" 2>> $LOG_FILE

if [ -f "$ARQ_BACKUP" ] && [ $(stat -c%s "$ARQ_BACKUP") -gt 1024 ]; then
    log "✅ Backup concluído: $(du -h "$ARQ_BACKUP" | cut -f1)"
else
    log "❌ Falha no backup"
    rm -f "$ARQ_BACKUP"
fi

unset PGPASSWORD

find "$BACKUP_DIR" -name "*.dump" -mtime +30 -delete

log "Backup finalizado"
EOF
chmod +x /usr/local/bin/backup_cgnat.sh

# 17.2 Script de monitoramento de disco
cat > /usr/local/bin/monitor_disco.sh << 'EOF'
#!/bin/bash
echo "=== MONITORAMENTO DE DISCO CGNAT ==="
echo "Data: $(date)"
echo ""
echo "📊 Tamanho do banco:"
cd /tmp && sudo -u postgres psql -d cgnat_logs -c "SELECT pg_size_pretty(pg_database_size('cgnat_logs')) as tamanho;" 2>/dev/null || echo "Erro ao consultar banco"
echo ""
echo "💾 Espaço em disco:"
df -h /
echo ""
echo "📁 Backups:"
du -sh /backup/cgnat/ 2>/dev/null || echo "Nenhum backup"
echo ""
echo "📁 /dev/shm:"
df -h /dev/shm
EOF
chmod +x /usr/local/bin/monitor_disco.sh

# 17.3 Script de sincronização MK-AUTH (COM expansão de variáveis)
print_header "17.3. CRIANDO SCRIPT DE SINCRONIZAÇÃO MK-AUTH"

cat > /usr/local/bin/sync_mkauth.sh << EOF
#!/bin/bash
# Script para sincronizar dados do MK-AUTH via SSH
# NUNCA DELETA clientes - apenas marca como inativo

echo "\$(date): Iniciando sincronização com MK-AUTH..."

MK_AUTH_IP="${MK_AUTH_IP}"
MK_AUTH_USER="${MK_AUTH_USER}"
MK_AUTH_PASS="${MK_AUTH_PASS}"
DB_USER="root"
DB_PASS="${MK_AUTH_DB_PASS}"
DB_NAME="mkradius"

TMP_FILE="/tmp/radacct_export_\$\$.csv"

echo "Conectando a \${MK_AUTH_IP}..."

sshpass -p "\${MK_AUTH_PASS}" ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \${MK_AUTH_USER}@\${MK_AUTH_IP} \
"mysql -u \${DB_USER} -p\${DB_PASS} -B -N -e '
SELECT
    login,
    nome,
    ip
FROM \${DB_NAME}.sis_cliente
WHERE cli_ativado = \"s\"
AND ip IS NOT NULL
AND ip != \"\"
UNION
SELECT
    username,
    nome,
    ip
FROM \${DB_NAME}.sis_adicional
WHERE bloqueado = \"nao\"
AND ip IS NOT NULL
AND ip != \"\"
'" > "\${TMP_FILE}"

if [ -s "\${TMP_FILE}" ]; then
    CLIENTES=\$(wc -l < "\${TMP_FILE}")
    echo "Dados exportados do MK-AUTH: \${CLIENTES} clientes"

    sudo -u postgres psql -d cgnat_logs << SQL
    CREATE TEMP TABLE temp_clientes (
        login text,
        nome text,
        ip_privado text
    );

    COPY temp_clientes (login, nome, ip_privado)
    FROM '\${TMP_FILE}'
    DELIMITER E'\t'
    CSV;

    ALTER TABLE clientes ADD COLUMN IF NOT EXISTS ativo BOOLEAN DEFAULT TRUE;
    ALTER TABLE clientes ADD COLUMN IF NOT EXISTS data_inativacao TIMESTAMP;

    UPDATE clientes c
    SET
        nome = t.nome,
        ip_privado = t.ip_privado::inet,
        ativo = true,
        data_inativacao = NULL
    FROM temp_clientes t
    WHERE c.login = t.login;

    INSERT INTO clientes (login, nome, ip_privado, ativo)
    SELECT
        t.login,
        t.nome,
        t.ip_privado::inet,
        true
    FROM temp_clientes t
    LEFT JOIN clientes c ON t.login = c.login
    WHERE c.login IS NULL;

    UPDATE clientes
    SET ativo = false,
        data_inativacao = NOW()
    WHERE login NOT IN (SELECT login FROM temp_clientes)
    AND ativo = true;

    SELECT 'Clientes ativos: ' || COUNT(*) FILTER (WHERE ativo = true) as ativos,
           'Clientes inativos: ' || COUNT(*) FILTER (WHERE ativo = false) as inativos
    FROM clientes;
SQL

    rm -f "\${TMP_FILE}"
else
    echo "ERRO: Não foi possível exportar dados do MK-AUTH"
fi

echo "\$(date): Sincronização MK-AUTH concluída."
EOF

chmod +x /usr/local/bin/sync_mkauth.sh
print_success "Script de sincronização MK-AUTH criado"

# 17.4 Script de recuperação do PostgreSQL (manual)
print_header "17.4. CRIANDO SCRIPT DE RECUPERAÇÃO DO POSTGRESQL"

cat > /usr/local/bin/recuperar_postgres.sh << 'EOF'
#!/bin/bash
# ============================================================
# RECUPERAÇÃO DO POSTGRESQL (MANUAL)
# ============================================================

# Carregar variáveis de ambiente do CGNAT
if [ -f /etc/cgnat/db.env ]; then
    source /etc/cgnat/db.env
else
    echo "❌ Arquivo /etc/cgnat/db.env não encontrado!"
    echo "   Execute o instalador novamente ou crie o arquivo manualmente."
    exit 1
fi

echo "========================================"
echo "  🔧 RECUPERANDO POSTGRESQL CGNAT"
echo "  Data: $(date)"
echo "========================================"

echo "1. Parando serviços..."
systemctl stop postgresql@15-main 2>/dev/null
systemctl stop postgresql@17-main 2>/dev/null

echo "2. Verificando clusters..."
pg_lsclusters

if pg_lsclusters 2>/dev/null | grep -q "17.*online"; then
    echo "3. Removendo cluster PostgreSQL 17..."
    pg_dropcluster 17 main --stop 2>/dev/null
fi

echo "4. Verificando porta 5432..."
if ss -tlnp 2>/dev/null | grep -q ":5432"; then
    echo "  ⚠️ Porta 5432 ocupada. Matando processo..."
    fuser -k 5432/tcp 2>/dev/null
    sleep 2
fi

echo "5. Iniciando PostgreSQL 15..."
pg_ctlcluster 15 main start --force 2>/dev/null

if [ $? -eq 0 ]; then
    echo "  ✅ Cluster 15 iniciado com sucesso!"
else
    echo "  ⚠️ Falha na recuperação. Resetando WAL..."
    pg_resetwal -f /var/lib/postgresql/15/main 2>/dev/null
    echo "  🔄 Iniciando cluster..."
    pg_ctlcluster 15 main start 2>/dev/null
fi

sleep 3

echo ""
echo "6. Status final:"
pg_lsclusters

if pg_lsclusters 2>/dev/null | grep -q "15.*online"; then
    echo ""
    echo "  ✅ PostgreSQL 15 rodando com sucesso!"

    echo ""
    echo "7. Verificando usuários..."
    sudo -u postgres psql -c "SELECT 1 FROM pg_user WHERE usename='cgnat_admin';" 2>/dev/null | grep -q 1 || {
        echo "  🔄 Recriando usuários..."
        sudo -u postgres psql -c "CREATE USER cgnat_sync WITH PASSWORD '${DB_PASS_SYNC}';" 2>/dev/null
        sudo -u postgres psql -c "CREATE USER cgnat_admin WITH PASSWORD '${DB_PASS_CGNAT}';" 2>/dev/null
        sudo -u postgres psql -c "CREATE DATABASE cgnat_logs OWNER cgnat_sync;" 2>/dev/null
        sudo -u postgres psql -c "GRANT ALL PRIVILEGES ON DATABASE cgnat_logs TO cgnat_sync;" 2>/dev/null
        sudo -u postgres psql -c "GRANT ALL PRIVILEGES ON DATABASE cgnat_logs TO cgnat_admin;" 2>/dev/null
    }

    echo ""
    echo "  ✅ Recuperação concluída!"
else
    echo ""
    echo "  ❌ Falha ao iniciar PostgreSQL 15"
    echo "  Verifique: sudo tail -50 /var/log/postgresql/postgresql-15-main.log"
fi

echo "========================================"
EOF

chmod +x /usr/local/bin/recuperar_postgres.sh
print_success "Script de recuperação do PostgreSQL criado (manual)"

# 17.5 Script de reinício de todos os serviços
print_header "17.5. CRIANDO SCRIPT DE REINÍCIO DE SERVIÇOS"

cat > /usr/local/bin/reiniciar_tudo.sh << 'EOF'
#!/bin/bash
# ============================================================
# REINICIAR TODOS OS SERVIÇOS IPv6 LGPD
# ============================================================

echo "========================================"
echo "  🔄 REINICIANDO TODOS OS SERVIÇOS"
echo "  Data: $(date)"
echo "========================================"

echo "1. Reiniciando PostgreSQL..."
systemctl restart postgresql@15-main

echo "2. Reiniciando Apache..."
systemctl restart apache2

echo "3. Reiniciando Cron..."
systemctl restart cron

echo ""
echo "4. Verificando status dos serviços:"
for svc in postgresql@15-main apache2 cron; do
    if systemctl is-active --quiet "$svc"; then
        echo "  ✅ $svc: ativo"
    else
        echo "  ❌ $svc: INATIVO"
    fi
done

echo ""
echo "========================================"
echo "  ✅ REINÍCIO CONCLUÍDO"
echo "========================================"
EOF
chmod +x /usr/local/bin/reiniciar_tudo.sh
print_success "Script de reinício criado"

# 17.6 Script de monitoramento em tempo real no terminal
print_header "17.6. CRIANDO SCRIPT DE MONITORAMENTO TERMINAL"

cat > /usr/local/bin/monitor_cgnat.sh << 'EOF'
#!/bin/bash
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
NC='\033[0m'
BOLD='\033[1m'

show_dashboard() {
    STATS_DB=$(cd /tmp && sudo -u postgres psql -d cgnat_logs -t -A -F'|' -c "
        SELECT
            (SELECT COUNT(*) FROM historico_ipv6),
            (SELECT COUNT(*) FROM historico_ipv6 WHERE ativo = TRUE),
            COALESCE((SELECT TO_CHAR(MAX(atualizado_em), 'YYYY-MM-DD HH24:MI:SS') FROM historico_ipv6 WHERE ativo = TRUE), ''),
            pg_size_pretty(pg_database_size('cgnat_logs')),
            (SELECT COUNT(*) FROM clientes),
            (SELECT COUNT(*) FROM clientes WHERE ativo = true),
            (SELECT COUNT(*) FROM clientes WHERE ipv6_prefix IS NOT NULL AND ipv6_prefix <> ''),
            COALESCE((SELECT n_live_tup || ':' || n_dead_tup || ':' || COALESCE(round(n_dead_tup::numeric / NULLIF(n_live_tup, 0) * 100, 2), 0) FROM pg_stat_all_tables WHERE schemaname = 'public' AND relname = 'historico_ipv6'), '0:0:0')
    " 2>/dev/null)

    IFS='|' read -r TOTAL_HIST ATIVOS_HIST ULTIMO_SYNC DB_SIZE TOT_CLI ATI_CLI IPV6_CLI AV_DATA <<< "$STATS_DB"
    IFS=':' read -r VIVOS MORTOS PERC <<< "$AV_DATA"

    DISCO_LINE=$(df -Ph / | awk 'NR==2 {print $3 " de " $2 " (" $5 ")"}')
    DISCO_PERC=$(df -P / | awk 'NR==2 {print $5}' | tr -d '%')
    SHM_LINE=$(df -Ph /dev/shm | awk 'NR==2 {print $3 " de " $2 " (" $5 ")"}')

    clear
    echo "==============================================================================="
    echo "          🌐 DASHBOARD IPv6 MIKROTIK LGPD - $(date '+%d/%m/%Y %H:%M:%S')"
    echo "==============================================================================="
    echo ""

    echo -e "${CYAN}🔹 SERVIÇOS:${NC}"
    for SVC in "postgresql@15-main:postgresql@15-main" "apache2:apache2" "cron:cron (sync IPv6)"; do
        UNIT="${SVC%%:*}"
        LABEL="${SVC##*:}"
        if systemctl is-active --quiet "$UNIT" 2>/dev/null; then
            echo -e "  ${GREEN}✅${NC} ${LABEL}: rodando"
        else
            echo -e "  ${RED}❌${NC} ${LABEL}: PARADO!"
        fi
    done
    echo ""

    echo -e "${CYAN}🔹 HISTÓRICO IPv6:${NC}"
    echo -e "  ${MAGENTA}📊${NC} Total de registros: ${BOLD}${TOTAL_HIST:-0}${NC}"
    echo -e "  ${MAGENTA}🟢${NC} Prefixos ativos agora: ${BOLD}${ATIVOS_HIST:-0}${NC}"
    [ -n "$ULTIMO_SYNC" ] && echo -e "  ${MAGENTA}🕐${NC} Última atualização MikroTik: ${ULTIMO_SYNC}"
    echo ""

    echo -e "${CYAN}🔹 ESPAÇO:${NC}"
    echo -e "  ${MAGENTA}💾${NC} Disco: ${DISCO_LINE}"
    echo -e "  ${MAGENTA}💾${NC} /dev/shm: ${SHM_LINE}"
    echo -e "  ${MAGENTA}🗄️${NC} Banco: ${DB_SIZE:-N/A}"
    echo ""

    echo -e "${CYAN}🔹 AUTOVACUUM:${NC}"
    if [ "${VIVOS:-0}" -gt 0 ]; then
        if [ "$PERC" = "0.00" ] || [ "$PERC" = "0" ] || [ -z "$PERC" ]; then
            echo -e "  ${GREEN}✅${NC} historico_ipv6: ${VIVOS} vivos, 0 mortos"
        else
            echo -e "  ${YELLOW}⚠️${NC} historico_ipv6: ${VIVOS} vivos, ${MORTOS} mortos (${PERC}%)"
        fi
    else
        echo -e "  ${YELLOW}⚠️${NC} Aguardando estatísticas..."
    fi
    echo ""

    echo -e "${CYAN}🔹 CLIENTES:${NC}"
    echo -e "  ${MAGENTA}👥${NC} Total: ${TOT_CLI:-0}"
    echo -e "  ${MAGENTA}👥${NC} Ativos: ${ATI_CLI:-0}"
    echo -e "  ${MAGENTA}🌐${NC} Com IPv6: ${IPV6_CLI:-0}"
    echo ""

    echo -e "${CYAN}🔹 ALERTAS:${NC}"
    ALERTA=0
    if [ -n "$DISCO_PERC" ] && [ "$DISCO_PERC" -gt 80 ]; then
        echo -e "  ${RED}⚠️${NC} Disco em ${DISCO_PERC}%"
        ALERTA=1
    fi
    if [ -f /var/log/cgnat/sync_ipv6.log ]; then
        ERRORS=$(tail -50 /var/log/cgnat/sync_ipv6.log 2>/dev/null | grep -ciE "error|traceback|failed")
        if [ "$ERRORS" -gt 0 ]; then
            echo -e "  ${RED}⚠️${NC} ${ERRORS} falhas recentes em sync_ipv6.log"
            ALERTA=1
        fi
    fi
    if [ $ALERTA -eq 0 ]; then
        echo -e "  ${GREEN}✅${NC} Nenhum erro"
    fi

    echo ""
    echo "==============================================================================="
    echo "  🔄 Atualiza a cada 5 segundos | Ctrl+C para sair"
    echo ""
    echo "  ✅ Para retornar ao Dashboard use o comando : monitor_cgnat.sh"
    echo "==============================================================================="
}

while true; do
    show_dashboard
    sleep 5
done
EOF
chmod +x /usr/local/bin/monitor_cgnat.sh

grep -q "monitor_cgnat.sh" /root/.bashrc || echo '[[ $- == *i* ]] && /usr/local/bin/monitor_cgnat.sh' >> /root/.bashrc

print_success "Script de monitoramento criado e ativado no login SSH"

# 17.6.1 Configurar login automático no tty1
mkdir -p /etc/systemd/system/getty@tty1.service.d/

cat > /etc/systemd/system/getty@tty1.service.d/override.conf << 'EOF'
[Service]
ExecStart=
ExecStart=-/sbin/agetty --autologin root --noclear %I $TERM
Type=idle
EOF

systemctl daemon-reload
print_success "Login automático configurado no tty1"

# 17.6.2 Reiniciar getty
systemctl restart getty@tty1.service

print_success "✅ Monitor configurado no console físico!"

print_header "INICIANDO MONITORAMENTO"

# 17.7 Script de alerta Telegram e resumo diário
print_header "17.7. CRIANDO SCRIPT DE ALERTAS TELEGRAM"

cat > /usr/local/bin/check_space.sh << EOF
#!/bin/bash
TELEGRAM_TOKEN="${TEL_TOKEN}"
TELEGRAM_CHAT_ID="${TEL_CHAT_ID}"
TELEGRAM_ENVIO="${TEL_ENVIO}"
MAX_TENTATIVAS="${MAX_TENTATIVAS}"
LIMITE_DISCO=75
LOG_FILE="/var/log/cgnat/space_alerts.log"
TEMP_FILE="/tmp/telegram_alert_last.txt"

log_msg() { echo "\$(date '+%Y-%m-%d %H:%M:%S') - \$1" >> "\$LOG_FILE"; }

enviar_telegram() {
    local MENSAGEM="\$1"
    local TENTATIVAS=0
    local TG_HOST="api.telegram.org"
    if [ "\$TELEGRAM_ENVIO" = "SIM" ]; then
        while [ \$TENTATIVAS -lt \$MAX_TENTATIVAS ]; do
            if curl -s -X POST "https://\${TG_HOST}/bot\${TELEGRAM_TOKEN}/sendMessage" \\
                -d chat_id="\${TELEGRAM_CHAT_ID}" -d text="\${MENSAGEM}" -d parse_mode="HTML" >/dev/null 2>&1; then
                log_msg "✅ Mensagem enviada ao Telegram"
                return 0
            fi
            TENTATIVAS=\$((TENTATIVAS + 1))
            sleep 2
        done
        log_msg "❌ Falha ao enviar mensagem ao Telegram"
        return 1
    fi
}

case "\$1" in
    --resumo|--resumo-force)
        HOJE=\$(date +%Y%m%d)
        if [ "\$1" != "--resumo-force" ] && [ -f "\$TEMP_FILE" ] && [ "\$(cat "\$TEMP_FILE")" = "\$HOJE" ]; then
            echo "ℹ️ Resumo já enviado hoje. Use --resumo-force para forçar."
            exit 0
        fi
        DISCO_INFO=\$(df -Ph / | awk 'NR==2 {print \$3 " de " \$2 " (" \$5 ")"}')
        DB_SIZE=\$(cd /tmp && sudo -u postgres psql -d cgnat_logs -t -c "SELECT pg_size_pretty(pg_database_size('cgnat_logs'));" 2>/dev/null | xargs)
        TOTAL_CLIENTES=\$(cd /tmp && sudo -u postgres psql -d cgnat_logs -t -c "SELECT COUNT(*) FROM clientes;" 2>/dev/null | xargs)
        LOGS_HOJE=\$(cd /tmp && sudo -u postgres psql -d cgnat_logs -t -c "SELECT COUNT(*) FROM historico_ipv6 WHERE DATE(data_inicio) = CURRENT_DATE;" 2>/dev/null | xargs)
        TOTAL_ATIVOS=\$(cd /tmp && sudo -u postgres psql -d cgnat_logs -t -c "SELECT COUNT(*) FROM historico_ipv6 WHERE ativo = TRUE;" 2>/dev/null | xargs)
        MSG="📊 RESUMO DIÁRIO - IPv6 MIKROTIK LGPD

📌 Host: \$(hostname)
🕐 Data/Hora: \$(date '+%d/%m/%Y %H:%M:%S')

💾 DISCO: \${DISCO_INFO}
🗄️ BANCO: \${DB_SIZE} | Hoje: \${LOGS_HOJE} | Ativos: \${TOTAL_ATIVOS}
👥 CLIENTES: \${TOTAL_CLIENTES}

🔗 Dashboard: http://\$(hostname -I | awk '{print \$1}')/cgnat/"
        enviar_telegram "\$MSG"
        echo "\$HOJE" > "\$TEMP_FILE"
        ;;
    --test)
        enviar_telegram "🧪 Teste de conexão - IPv6 MikroTik LGPD%0AHost: \$(hostname)%0AData: \$(date)"
        ;;
    *)
        USO_DISCO=\$(df -P / | awk 'NR==2 {print \$5}' | tr -d '%')
        if [ -n "\$USO_DISCO" ] && [ "\$USO_DISCO" -gt "\$LIMITE_DISCO" ]; then
            log_msg "⚠️ ALERTA: Disco em \${USO_DISCO}%"
            enviar_telegram "🚨 ALERTA DE DISCO - IPv6 MIKROTIK%0AHost: \$(hostname)%0AUso: \${USO_DISCO}% (Limite: \${LIMITE_DISCO}%)"
        else
            log_msg "✅ Disco: \${USO_DISCO}% (OK)"
        fi
        ;;
esac
EOF
chmod +x /usr/local/bin/check_space.sh
print_success "Script de alertas Telegram criado"

# ============================================================
# BLOCO 18 — FINALIZAÇÃO E VALIDAÇÃO
# ============================================================

print_header "18. SINCRONIZAÇÃO INICIAL E VALIDAÇÃO"

print_info "Executando sincronização inicial com MK-AUTH (${MK_AUTH_IP})..."
if /usr/local/bin/sync_mkauth.sh; then
    print_success "  ✅ Sincronização inicial MK-AUTH concluída"
else
    print_warning "  ⚠️ Falha na sincronização inicial MK-AUTH (o cron tentará novamente em 2 min)"
fi

print_info "Executando sincronização inicial IPv6 com MikroTik (${MIKROTIK_IP}:${MIKROTIK_PORT})..."
if /usr/local/bin/sync_ipv6_mikrotik.sh; then
    TOTAL_IPV6_INIT=$(cd /tmp && sudo -u postgres psql -d cgnat_logs -t -c "SELECT COUNT(*) FROM historico_ipv6 WHERE ativo = TRUE;" 2>/dev/null | xargs)
    print_success "  ✅ Sincronização inicial IPv6 concluída (${TOTAL_IPV6_INIT:-0} prefixos ativos)"
else
    print_warning "  ⚠️ Falha na sincronização inicial MikroTik (o cron tentará novamente em 1 min)"
fi
echo ""

print_info "Verificando serviços essenciais..."
SERVICOS_OK=true
for svc in postgresql@15-main apache2 cron; do
    if systemctl is-active --quiet "$svc"; then
        print_success "  ✅ $svc: ativo"
    else
        print_warning "  ⚠️ $svc: INATIVO"
        SERVICOS_OK=false
    fi
done

print_info "Verificando conexão com PostgreSQL..."
if sudo -u postgres psql -d cgnat_logs -c "SELECT 1;" >/dev/null 2>&1; then
    print_success "  ✅ Banco cgnat_logs acessível"
else
    print_warning "  ⚠️ Não foi possível conectar ao banco"
fi

print_info "Verificando tabelas..."
TABELAS=$(sudo -u postgres psql -d cgnat_logs -t -c "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='public';" 2>/dev/null | tr -d ' ')
if [ "$TABELAS" -ge 4 ] 2>/dev/null; then
    print_success "  ✅ $TABELAS tabelas encontradas"
else
    print_warning "  ⚠️ Apenas $TABELAS tabelas encontradas (esperado: 4+)"
fi

print_info "Verificando /dev/shm..."
df -h /dev/shm | tail -1

echo ""
echo "============================================================"
echo -e "${GREEN}✅ INSTALAÇÃO CONCLUÍDA COM SUCESSO!${NC}"
echo "============================================================"
echo ""
echo "📌 PRÓXIMOS PASSOS:"
echo ""
echo "  1. Acesse a interface web:"
echo "     http://$(hostname -I | awk '{print $1}')/cgnat/login.php"
echo ""
echo "  2. Credenciais padrão (senha inicial: 1234):"
echo "     - admin     (Administrador)"
echo "     - juridico  (Departamento Jurídico)"
echo "     - operador  (Operador)"
echo ""
echo "  3. Configuração aplicada para sincronização IPv6 MikroTik via SSH:"
echo "     IP: ${MIKROTIK_IP}  |  Usuário: ${MIKROTIK_USER}  |  Porta: ${MIKROTIK_PORT}"
echo "     (o script /usr/local/bin/sync_ipv6_mikrotik.sh usa essas credenciais)"
echo ""
echo "  4. Scripts úteis instalados em /usr/local/bin/:"
echo "     - backup_cgnat.sh          (backup diário)"
echo "     - monitor_disco.sh         (monitoramento)"
echo "     - sync_mkauth.sh           (sync MK-AUTH)"
echo "     - sync_ipv6_mikrotik.sh    (sync IPv6 Mikrotik)"
echo "     - recuperar_postgres.sh    (recuperação manual)"
echo "     - reiniciar_tudo.sh        (reinício de serviços)"
echo ""
echo "  5. Logs em /var/log/cgnat/"
echo "  6. Credenciais do banco em /etc/cgnat/db.env (chmod 600)"
echo ""
if [ "$SERVICOS_OK" = false ]; then
    print_warning "⚠️ Alguns serviços não estão ativos - verifique manualmente!"
fi
echo "============================================================"
echo "📡 WEBLINE TELECOM - LGPD IPv6 MIKROTIK v1.0"
echo "============================================================"
