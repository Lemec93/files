#!/bin/bash

########################################
# VARIABLES À MODIFIER
########################################
KEYCLOAK_VERSION="26.0.7"
DOMAIN="auth.mondomaine.com"
ADMIN_USER="admin"
ADMIN_PASSWORD="MotDePasseSuperSecurise123"
########################################

set -e

echo "🚀 Mise à jour du système..."
apt update && apt upgrade -y

echo "📦 Installation des dépendances..."
apt install -y openjdk-17-jdk wget tar nginx certbot python3-certbot-nginx

echo "💾 Téléchargement de Keycloak $KEYCLOAK_VERSION..."
cd /opt
wget https://github.com/keycloak/keycloak/releases/download/${KEYCLOAK_VERSION}/keycloak-${KEYCLOAK_VERSION}.tar.gz
tar -xvzf keycloak-${KEYCLOAK_VERSION}.tar.gz
mv keycloak-${KEYCLOAK_VERSION} keycloak
rm keycloak-${KEYCLOAK_VERSION}.tar.gz

echo "👤 Création de l'utilisateur keycloak..."
useradd -r -d /opt/keycloak -s /sbin/nologin keycloak
chown -R keycloak:keycloak /opt/keycloak

echo "⚙️ Configuration de Keycloak..."
cat <<EOF > /opt/keycloak/conf/keycloak.conf
hostname=https://${DOMAIN}
hostname-strict=true
hostname-strict-https=true
proxy=edge
http-enabled=true
http-port=8080
EOF
chown keycloak:keycloak /opt/keycloak/conf/keycloak.conf

echo "🔨 Build Keycloak en mode production..."
sudo -u keycloak /opt/keycloak/bin/kc.sh build

echo "🗄 Création du service systemd..."
cat <<EOF > /etc/systemd/system/keycloak.service
[Unit]
Description=Keycloak Server
After=network.target

[Service]
User=keycloak
Group=keycloak
WorkingDirectory=/opt/keycloak
ExecStart=/opt/keycloak/bin/kc.sh start --optimized
Restart=always
RestartSec=10
Environment=JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable keycloak

echo "🌐 Configuration Nginx..."
cat <<EOF > /etc/nginx/sites-available/keycloak.conf
server {
    listen 80;
    server_name ${DOMAIN};

    location / {
        proxy_pass http://127.0.0.1:8080;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
    }
}
EOF

ln -s /etc/nginx/sites-available/keycloak.conf /etc/nginx/sites-enabled/
nginx -t
systemctl restart nginx

echo "🔑 Génération du certificat SSL..."
certbot --nginx -d ${DOMAIN} --non-interactive --agree-tos -m admin@${DOMAIN}

echo "👨‍💻 Création de l'administrateur Keycloak..."
sudo -u keycloak /opt/keycloak/bin/kc.sh create-admin --user ${ADMIN_USER} --password ${ADMIN_PASSWORD}

echo "🚀 Démarrage de Keycloak..."
systemctl start keycloak

echo "✅ Installation terminée !"
echo "🌍 Accédez à : https://${DOMAIN}"
echo "👤 Admin : ${ADMIN_USER}"
echo "🔑 Mot de passe : ${ADMIN_PASSWORD}"
