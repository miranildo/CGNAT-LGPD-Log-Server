# 🚀 CGNAT LGPD - Instalador Automático

**Sistema completo de consulta CGNAT para atendimento à LGPD**

> Versão otimizada WEBLINE TELECOM - João Pessoa - PB

## 📋 O que é?

Sistema para coletar, armazenar e consultar logs de CGNAT do Cisco ASR1001-X, com identificação de clientes via integração com MK-AUTH, totalmente em conformidade com a LGPD.

Credenciais Inicial:

USUÁRIO: admin  
SENHA: 1234

## ⚡ Antes de executar o script de instalação ajuste seu parâmetros de acordo com sua rede
```bash

# ============================================================
# CONFIGURAÇÕES
# ============================================================
DB_PASS_CGNAT="Abc@00000000"
DB_PASS_PARSER="Abc@00000000"
MK_AUTH_IP="172.31.254.2"
MK_AUTH_USER="root"
MK_AUTH_PASS="000000000@Abcd"
MK_AUTH_DB_PASS="vertrigo"
MK_AUTH_DB_TABLE="mkradius"
CISCO_IP="192.168.100.1"
CISCO_USER="admin"
CISCO_PASS="Abc00000"
TIMEZONE="America/Recife"
TEL_TOKEN="SEU_TOKEN_TELEGRAM"
TEL_CHAT_ID="SEU_ID_TELEGRAM"
TEL_ENVIO="SIM"
MAX_TENTATIVAS="3"

```

## ⚡ Instalação Rápida

```bash
bash <(curl -s https://raw.githubusercontent.com/miranildo/CGNAT-LGPD-Log-Server/main/install_lgpd_lite-cgnat.sh)
```
```bash
bash <(curl -s https://raw.githubusercontent.com/miranildo/CGNAT-LGPD-Log-Server/main/install_lgpd-ipv6.sh)
```

## ⚡ Instalação Local

```bash
wget -O install_lgpd_lite-cgnat.sh https://raw.githubusercontent.com/miranildo/CGNAT-LGPD-Log-Server/main/install_lgpd_lite-cgnat.sh
chmod +x install_lgpd_lite-cgnat.sh
./install_lgpd_lite-cgnat.sh
```
```bash
wget -O install_lgpd-ipv6.sh https://raw.githubusercontent.com/miranildo/CGNAT-LGPD-Log-Server/main/install_lgpd-ipv6.sh
chmod +x install_lgpd-ipv6.sh
./install_lgpd-ipv6.sh
```
