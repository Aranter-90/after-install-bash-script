#!/bin/bash
# ================================================
# after install VPS Setup Script (Debian/Ubuntu)
# Безопасная первичная настройка после установки ОС
# Автор: Aranter-90 with Grok
# ================================================

set -euo pipefail

echo "=== Initial VPS Hardening Script ==="
echo "Запуск от root. Будьте внимательны."

# ====================== 1. Обновление системы ======================
echo -e "\n[1/5] Обновление системы..."
apt-get update -qq
apt-get upgrade -y -qq
apt-get install -y curl wget git sudo unattended-upgrades apt-listchanges

# ====================== 2. Создание пользователя ======================
echo -e "\n[2/5] Создание нового пользователя с правами sudo"

while true; do
    read -rp "Введите имя нового пользователя: " USERNAME
    if [[ "$USERNAME" =~ ^[a-z_][a-z0-9_-]*$ ]] && [ ${#USERNAME} -le 32 ]; then
        if ! id "$USERNAME" &>/dev/null; then
            break
        else
            echo "Пользователь $USERNAME уже существует. Попробуйте другое имя."
        fi
    else
        echo "Некорректное имя пользователя. Используйте только строчные буквы, цифры, _ и -"
    fi
done

# Создаём пользователя
useradd -m -s /bin/bash "$USERNAME"
usermod -aG sudo "$USERNAME"

# Установка пароля
echo -e "\nПридумайте пароль для пользователя $USERNAME"
while true; do
    read -s -rp "Пароль: " PASSWORD1
    echo
    read -s -rp "Повторите пароль: " PASSWORD2
    echo
    if [ "$PASSWORD1" = "$PASSWORD2" ] && [ -n "$PASSWORD1" ]; then
        echo "$USERNAME:$PASSWORD1" | chpasswd
        echo "Пароль успешно установлен."
        break
    else
        echo "Пароли не совпадают или пустые. Попробуйте ещё раз."
    fi
done

# ====================== 3. Отключение root по SSH ======================
echo -e "\n[3/5] Отключение прямого входа root по SSH..."

SSHD_CONFIG="/etc/ssh/sshd_config"

# Создаём бэкап
cp "$SSHD_CONFIG" "${SSHD_CONFIG}.bak.$(date +%F-%H%M)"

sed -i 's/^#\?PermitRootLogin.*/PermitRootLogin no/' "$SSHD_CONFIG"
sed -i 's/^#\?PasswordAuthentication.*/PasswordAuthentication yes/' "$SSHD_CONFIG"
sed -i 's/^#\?PubkeyAuthentication.*/PubkeyAuthentication yes/' "$SSHD_CONFIG"

# Перезапуск SSH
if systemctl restart sshd 2>/dev/null; then
    echo "SSH настроен успешно (root отключён)."
else
    echo "Ошибка перезапуска sshd. Проверьте конфиг вручную."
fi

# ====================== 4. Настройка автоматических обновлений ======================
echo -e "\n[4/5] Настройка автоматических обновлений безопасности..."

cat > /etc/apt/apt.conf.d/20auto-upgrades << EOF
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Download-Upgradeable-Packages "1";
APT::Periodic::AutocleanInterval "7";
APT::Periodic::Unattended-Upgrade "1";
EOF

cat > /etc/apt/apt.conf.d/50unattended-upgrades << 'EOF'
Unattended-Upgrade::Allowed-Origins {
    "${distro_id}:${distro_codename}-security";
    "${distro_id}:${distro_codename}-updates";
};
Unattended-Upgrade::Mail "root";
Unattended-Upgrade::Automatic-Reboot "false";
Unattended-Upgrade::Remove-Unused-Dependencies "true";
EOF

echo "Автоматические обновления безопасности настроены."

# ====================== 5. Установка и настройка Fail2Ban ======================
echo -e "\n[5/5] Установка Fail2Ban..."

apt-get install -y fail2ban

cat > /etc/fail2ban/jail.local << 'EOF'
[sshd]
enabled = true
port = ssh
filter = sshd
logpath = /var/log/auth.log
maxretry = 4
bantime = 1d
findtime = 10m
EOF

systemctl enable --now fail2ban

echo "Fail2Ban установлен и настроен на защиту SSH."

# ====================== Финальные рекомендации ======================
echo -e "\n\n=== Настройка завершена! ==="
echo "Теперь ВАЖНО:"
echo "1. Выйдите из root и попробуйте зайти под новым пользователем:"
echo "   ssh $USERNAME@YOUR_SERVER_IP"
echo "2. Настройте SSH-ключи (рекомендуется) и отключите PasswordAuthentication."
echo "3. Рассмотрите установку UFW:"
echo "   sudo apt install ufw"
echo "   sudo ufw allow OpenSSH"
echo "   sudo ufw enable"
echo ""
echo "Скрипт сохранён. Можешь выкладывать на GitHub."

# Добавляем полезные алиасы новому пользователю
cat >> /home/"$USERNAME"/.bashrc << 'EOF'

# Полезные алиасы
alias update='sudo apt update && sudo apt upgrade -y'
alias ll='ls -lah --color=auto'
alias df='df -h'
alias free='free -h'

EOF

chown "$USERNAME":"$USERNAME" /home/"$USERNAME"/.bashrc

echo "Готово!"
