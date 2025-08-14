#!/bin/bash

set -e

# --- ОБНОВЛЕНИЕ И УСТАНОВКА NANO ---
echo "[+] Обновление системы, очистка и установка nano..."
apt update
apt upgrade -y
apt dist-upgrade -y
apt autoremove -y
apt autoclean
apt install -y nano

# --- ЧАСОВОЙ ПОЯС И ВРЕМЯ ---
echo "[+] Настройка часового пояса и времени..."
timedatectl set-timezone Europe/Moscow
apt install -y chrony
systemctl enable chrony
systemctl restart chrony
timedatectl set-ntp true
timedatectl status

# --- СОЗДАНИЕ ПОЛЬЗОВАТЕЛЯ ---
echo "[+] Создание пользователя..."
read -p "Введите имя нового пользователя: " USERNAME
if id "$USERNAME" &>/dev/null; then
    echo "[!] Пользователь '$USERNAME' уже существует."
else
    adduser --disabled-password --gecos "" "$USERNAME"
    usermod -aG sudo "$USERNAME"
    echo "$USERNAME ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/$USERNAME
    chmod 440 /etc/sudoers.d/$USERNAME
    echo "[+] Пользователь '$USERNAME' создан с sudo без пароля."
fi

# --- НАСТРОЙКА SSH ---
echo "[+] Настройка SSH..."
read -p "Введите новый SSH порт (например, 2222): " SSH_PORT

mkdir -p /root/.ssh
chmod 700 /root/.ssh

mkdir -p /home/$USERNAME/.ssh
chmod 700 /home/$USERNAME/.ssh
chown $USERNAME:$USERNAME /home/$USERNAME/.ssh

cp /etc/ssh/sshd_config /etc/ssh/sshd_config.bak

sed -i "s/^#Port 22/Port $SSH_PORT/" /etc/ssh/sshd_config
sed -i "s/^Port 22/Port $SSH_PORT/" /etc/ssh/sshd_config

sed -i "s/^PermitRootLogin yes/PermitRootLogin no/" /etc/ssh/sshd_config
sed -i "s/^#PermitRootLogin prohibit-password/PermitRootLogin no/" /etc/ssh/sshd_config

sed -i "s/^#PasswordAuthentication yes/PasswordAuthentication no/" /etc/ssh/sshd_config
sed -i "s/^PasswordAuthentication yes/PasswordAuthentication no/" /etc/ssh/sshd_config

sed -i "s/^#PubkeyAuthentication yes/PubkeyAuthentication yes/" /etc/ssh/sshd_config
sed -i "s/^PubkeyAuthentication no/PubkeyAuthentication yes/" /etc/ssh/sshd_config

systemctl restart sshd

echo "[!] ВНИМАНИЕ!"
echo " - Папки ~/.ssh созданы для root и пользователя $USERNAME."
echo " - SSH порт сменён на $SSH_PORT."
echo " - Root-доступ и парольный вход отключены."
echo " - Вручную добавьте публичные ключи в:"
echo "       /root/.ssh/authorized_keys и /home/$USERNAME/.ssh/authorized_keys"
echo "   чтобы не потерять доступ по SSH!"

# --- НАСТРОЙКА FIREWALL (UFW) ---
echo "[+] Установка и настройка ufw (файрвол)..."

apt install -y ufw

ufw allow $SSH_PORT/tcp
ufw allow 443/tcp

ufw --force enable

echo "[+] Firewall ufw включен, порты $SSH_PORT и 443 открыты."

# --- ЗАПРЕТ ОТВЕТА НА ПИНГ ---
echo "[+] Запрет ответа на ping (ICMP Echo Reply)..."

sysctl -w net.ipv4.icmp_echo_ignore_all=1

echo "net.ipv4.icmp_echo_ignore_all = 1" >> /etc/sysctl.conf

sysctl -p

# --- ОТКЛЮЧЕНИЕ IPV6 ---
echo "[+] Отключение IPv6..."

sysctl -w net.ipv6.conf.all.disable_ipv6=1
sysctl -w net.ipv6.conf.default.disable_ipv6=1
sysctl -w net.ipv6.conf.lo.disable_ipv6=1

echo "net.ipv6.conf.all.disable_ipv6 = 1" >> /etc/sysctl.conf
echo "net.ipv6.conf.default.disable_ipv6 = 1" >> /etc/sysctl.conf
echo "net.ipv6.conf.lo.disable_ipv6 = 1" >> /etc/sysctl.conf

sysctl -p

# --- ВКЛЮЧЕНИЕ TCP BBR ---
echo "[+] Включение TCP BBR..."

modprobe tcp_bbr

lsmod | grep bbr

echo "tcp_bbr" > /etc/modules-load.d/bbr.conf

cat <<EOF >> /etc/sysctl.conf

# Enable BBR
net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr
EOF

sysctl -p

echo "Проверяем TCP congestion control:"
sysctl net.ipv4.tcp_congestion_control
