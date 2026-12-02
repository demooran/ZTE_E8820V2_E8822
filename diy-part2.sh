#!/usr/bin/env bash
# File name: diy-part2.sh
# Description: OpenWrt 22.03 Snapshot DIY script part 2 (After Update feeds)

# 1. تعيين اسم الجهاز (Hostname)
sed -i 's/OpenWrt/promax/g' package/base-files/files/bin/config_generate
sed -i 's/ImmortalWrt/promax/g' package/base-files/files/bin/config_generate

# 2. تفعيل الراديو افتراضياً
WIFI_FILE="package/kernel/mac80211/files/lib/wifi/mac80211.sh"
if [ -f "$WIFI_FILE" ]; then
    sed -i 's/disabled=1/disabled=0/g' "$WIFI_FILE"
fi

# 3. إعداد وضع AP والجسر br-lan وتمرير VLAN
mkdir -p package/base-files/files/etc/uci-defaults
cat << 'EOF' > package/base-files/files/etc/uci-defaults/90-set-ap-mode
#!/bin/sh

uci -q delete network.wan
uci -q delete network.wan6

uci set dhcp.lan.ignore='1'
uci set dhcp.lan.dynamicdhcp='0'
uci set dhcp.lan.ra='disabled'
uci set dhcp.lan.dhcpv6='disabled'
uci set dhcp.lan.ndp='disabled'

uci set network.lan.proto='static'
uci set network.lan.ipaddr='192.168.1.21'
uci set network.lan.netmask='255.255.255.0'
uci -q delete network.lan.dns
uci add_list network.lan.dns='8.8.8.8'
uci add_list network.lan.dns='1.1.1.1'
uci -q delete network.lan.gateway

uci -q set wireless.default_radio0.isolate='1'
uci -q set wireless.default_radio0.disassoc_low_ack='0'
if uci -q get wireless.default_radio1 >/dev/null 2>&1; then
    uci -q set wireless.default_radio1.isolate='1'
    uci -q set wireless.default_radio1.disassoc_low_ack='0'
fi

uci -q set wireless.default_radio0.ssid='Promax@2G'
uci -q set wireless.default_radio0.encryption='none'
if uci -q get wireless.default_radio1 >/dev/null 2>&1; then
    uci -q set wireless.default_radio1.ssid='Promax@5G'
    uci -q set wireless.default_radio1.encryption='none'
fi

for dev in $(uci show network 2>/dev/null | grep "=device" | cut -d'.' -f2 | cut -d'=' -f1); do
    if [ "$(uci -q get network.$dev.name)" = "br-lan" ]; then
        uci -q delete network.$dev.ports
        for p in lan1 lan2 lan3 lan4 wan; do
            uci add_list network.$dev.ports="$p"
        done
        uci set network.$dev.ipv6='0'
    fi
done

ip link set dev br-lan promisc on 2>/dev/null || true
ip link set dev eth0 promisc on 2>/dev/null || true

uci commit dhcp
uci commit network
uci commit wireless
exit 0
EOF
chmod +x package/base-files/files/etc/uci-defaults/90-set-ap-mode

RC_LOCAL="package/base-files/files/etc/rc.local"
if [ -f "$RC_LOCAL" ] && ! grep -q "promisc on" "$RC_LOCAL"; then
    sed -i '/exit 0/i ip link set dev br-lan promisc on 2>/dev/null || true\nip link set dev eth0 promisc on 2>/dev/null || true' "$RC_LOCAL"
fi

# 4. تعيين الدولة وطاقة البث
cat << 'EOF' > package/base-files/files/etc/uci-defaults/91-fix-wifi-power
#!/bin/sh
uci -q batch << 'EOB'
set wireless.@wifi-device[0].disabled='0'
set wireless.@wifi-device[0].country='PA'
set wireless.@wifi-device[0].txpower='36'
EOB
if uci -q get wireless.@wifi-device[1] >/dev/null 2>&1; then
    uci -q batch << 'EOB'
set wireless.@wifi-device[1].disabled='0'
set wireless.@wifi-device[1].country='PA'
set wireless.@wifi-device[1].txpower='36'
EOB
fi
uci commit wireless
wifi reload 2>/dev/null || true
exit 0
EOF
chmod +x package/base-files/files/etc/uci-defaults/91-fix-wifi-power

# 5. تعطيل خدمات غير مطلوبة في وضع AP
cat << 'EOF' > package/base-files/files/etc/uci-defaults/92-disable-router-services
#!/bin/sh
for svc in firewall eoip mwan3 odhcpd log dnsmasq; do
    if [ -x "/etc/init.d/$svc" ]; then
        "/etc/init.d/$svc" disable 2>/dev/null || true
        "/etc/init.d/$svc" stop 2>/dev/null || true
    fi
done
exit 0
EOF
chmod +x package/base-files/files/etc/uci-defaults/92-disable-router-services

# 6. ضبط مستودعات opkg على HTTP وتفعيل wpad-mbedtls وثيم Argon
cat << 'EOF' > package/base-files/files/etc/uci-defaults/93-fix-opkg-http
#!/bin/sh
if [ -f /etc/opkg/distfeeds.conf ]; then
    sed -i 's|https://|http://|g' /etc/opkg/distfeeds.conf
fi
exit 0
EOF
chmod +x package/base-files/files/etc/uci-defaults/93-fix-opkg-http

if [ -f .config ]; then
    sed -i '/CONFIG_PACKAGE_wpad-basic/d' .config
    sed -i '/CONFIG_PACKAGE_wpad-mini/d' .config
    sed -i '/CONFIG_PACKAGE_wpad-mesh/d' .config
    sed -i '/CONFIG_PACKAGE_wpad-wolfssl/d' .config
    sed -i '/CONFIG_PACKAGE_wpad-openssl/d' .config
    grep -q "^CONFIG_PACKAGE_wpad-mbedtls=" .config || echo "CONFIG_PACKAGE_wpad-mbedtls=y" >> .config
    grep -q "^CONFIG_PACKAGE_luci-theme-argon=" .config || echo "CONFIG_PACKAGE_luci-theme-argon=y" >> .config
fi

if [ -n "${GITHUB_WORKSPACE:-}" ] && [ -f "$GITHUB_WORKSPACE/bg.jpg" ]; then
    for BG_DIR in \
        "package/luci-theme-argon/htdocs/luci-static/argon/background" \
        "feeds/luci/themes/luci-theme-argon/htdocs/luci-static/argon/background" \
        "package/luci-theme-argon/root/www/luci-static/argon/background" \
        "feeds/luci/themes/luci-theme-argon/root/www/luci-static/argon/background"
    do
        if [ -d "$BG_DIR" ]; then
            cp -f "$GITHUB_WORKSPACE/bg.jpg" "$BG_DIR/bg.jpg"
        fi
    done
fi

cat << 'EOF' > package/base-files/files/etc/uci-defaults/94-argon-theme
#!/bin/sh
if [ -d /www/luci-static/argon ]; then
    uci set luci.main.mediaurlbase='/luci-static/argon'
    uci -q set argon.@global[0].bing_background='0'
    uci -q set argon.@global[0].mode='normal'
    uci commit luci
    uci -q commit argon
    rm -rf /tmp/luci-*
fi
exit 0
EOF
chmod +x package/base-files/files/etc/uci-defaults/94-argon-theme

# 7. إخفاء عناصر من قوائم LuCI بأمان
for MENU_FILE in $(find feeds/luci package -path "*/root/usr/share/luci/menu.d/*.json" 2>/dev/null); do
    case "$(basename "$MENU_FILE")" in
        *argon*config*.json|*opkg*.json|*packages*.json)
            rm -f "$MENU_FILE"
            continue
            ;;
    esac
    if grep -qE 'admin/system/opkg|admin/system/packages|admin/system/argon|admin/system/argon-config|admin/system/admin/dropbear|admin/system/admin/sshkeys|admin/system/admin/uhttpd' "$MENU_FILE"; then
        awk '
        /"admin\/system\/(opkg|packages|argon|argon-config|admin\/dropbear|admin\/sshkeys|admin\/uhttpd)":/ { skip=1; braces=0 }
        skip {
            for (i=1; i<=length($0); i++) {
                c = substr($0, i, 1)
                if (c == "{") braces++
                else if (c == "}") braces--
            }
            if (braces <= 0 && /}/) skip=0
            next
        }
        { print }
        ' "$MENU_FILE" > "$MENU_FILE.tmp" && mv "$MENU_FILE.tmp" "$MENU_FILE"
    fi
done

# 8. دمج vlanwizard إن وُجد وتأكيد تفعيل lldpd
if [ -n "${GITHUB_WORKSPACE:-}" ] && [ -f "$GITHUB_WORKSPACE/vlanwizard_full_backup.tar.gz" ]; then
    tar -xzf "$GITHUB_WORKSPACE/vlanwizard_full_backup.tar.gz" -C package/base-files/files/
    chmod +x package/base-files/files/etc/init.d/wizard 2>/dev/null || true
    cat << 'EOF' > package/base-files/files/etc/uci-defaults/95-enable-vlanwizard
#!/bin/sh
if [ -x /etc/init.d/wizard ]; then
    /etc/init.d/wizard enable 2>/dev/null || true
    /etc/init.d/wizard start 2>/dev/null || true
fi
rm -rf /tmp/luci-indexcache /tmp/luci-modulecache
exit 0
EOF
    chmod +x package/base-files/files/etc/uci-defaults/95-enable-vlanwizard
fi

if [ -f .config ]; then
    grep -q "^CONFIG_PACKAGE_lldpd=" .config || echo "CONFIG_PACKAGE_lldpd=y" >> .config
fi

# 9. دمج مجلد files المخصص (Wizard + English-only LuCI + Disable Dropbear + lldpd)
if [ -n "${GITHUB_WORKSPACE:-}" ] && [ -d "$GITHUB_WORKSPACE/files" ]; then
    cp -af "$GITHUB_WORKSPACE/files/." package/base-files/files/
    chmod 755 package/base-files/files/etc/init.d/wizard package/base-files/files/etc/init.d/wizard3 2>/dev/null || true
    chmod 755 package/base-files/files/etc/uci-defaults/97-custom-prefs 2>/dev/null || true
    rm -rf package/base-files/files/etc/dropbear package/base-files/files/etc/config/dropbear
fi

if [ -f .config ]; then
    sed -i '/CONFIG_PACKAGE_luci-i18n-.*-zh-cn/d' .config
    sed -i '/CONFIG_PACKAGE_luci-i18n-.*-ar/d' .config
    grep -q "^CONFIG_LUCI_LANG_en=" .config || echo "CONFIG_LUCI_LANG_en=y" >> .config
    grep -q "^CONFIG_PACKAGE_lldpd=" .config || echo "CONFIG_PACKAGE_lldpd=y" >> .config
fi
