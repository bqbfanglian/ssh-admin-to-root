#!/bin/bash
set -euo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
umask 077
die() { echo "错误：$*" >&2; exit 1; }
[[ $EUID == 0 ]] || die "请在 admin 下运行 sudo bash root.sh"
cfg=/etc/ssh/sshd_config
key=/etc/ssh/lightsail-admin-root.pub
begin='# BEGIN lightsail-admin-root'
end='# END lightsail-admin-root'
[[ -f $cfg && ! -L $cfg ]] || die "需要标准 sshd_config 文件"
exec 9>/run/lightsail-admin-root.lock
flock -n 9 || die "已有脚本在运行"
systemctl is-active --quiet ssh || die "需要正在运行的 Debian ssh.service"
sshd -t
tmp=$(mktemp -d /etc/ssh/.admin-root.XXXXXXXX)
changed=0
added=0
cleanup() {
    if ((changed)); then
        echo "正在恢复原配置" >&2
        mv -f "$tmp/original" "$cfg" && systemctl reload ssh || echo "请检查备份 $backup" >&2
    fi
    if ((added)); then rm -f "$key"; fi
    rm -rf -- "$tmp"
}
trap cleanup EXIT
trap 'exit 1' INT TERM HUP
cp -p "$cfg" "$tmp/new"
case ${1:-enable} in
enable)
    if grep -Fxq "$begin" "$cfg"; then
        echo "已有配置。如需换密钥，请先运行 sudo bash root.sh undo"
        exit 0
    fi
    [[ ! -e $key && ! -L $key ]] || die "$key 已存在，请检查"
    # 以 admin 身份读取，避免 root 跟随用户控制的符号链接。
    sudo -u admin -- cat /home/admin/.ssh/authorized_keys > "$tmp/source"
    keys=()
    while read -r kind data rest || [[ -n $kind ]]; do
        case "$kind" in
            ssh-rsa|ssh-ed25519|ecdsa-sha2-nistp256|ecdsa-sha2-nistp384|ecdsa-sha2-nistp521) ;;
            *) continue ;;
        esac
        printf '%s %s\n' "$kind" "$data" > "$tmp/check"
        fp=$(ssh-keygen -lf "$tmp/check" 2>/dev/null) || continue
        keys+=("$kind $data")
        echo "${#keys[@]}) $fp"
    done < "$tmp/source"
    (("${#keys[@]}" > 0)) || die "未找到可用的普通 admin 公钥"
    read -rp "确认指纹后输入要授权给 root 的编号（回车取消）：" n
    [[ $n =~ ^[1-9][0-9]{0,4}$ ]] && ((n <= ${#keys[@]})) || die "已取消"
    printf '%s\n' "${keys[n-1]}" > "$tmp/pub"
    client=${SSH_CONNECTION:-127.0.0.1}
    context="user=root,host=localhost,addr=${client%% *}"
    paths=$(sshd -T -C "$context" | sed -n 's/^authorizedkeysfile //p')
    case "$paths" in
        '.ssh/authorized_keys'|'.ssh/authorized_keys .ssh/authorized_keys2') ;;
        *) die "非标准 AuthorizedKeysFile，请手动检查" ;;
    esac
    cat >> "$tmp/new" <<EOF

$begin
Match User root
    PermitRootLogin prohibit-password
    PubkeyAuthentication yes
    AuthenticationMethods publickey
    AuthorizedKeysFile $key $paths
$end
EOF
    sshd -T -f "$tmp/new" -C "$context" > "$tmp/test"
    grep -Eq '^permitrootlogin (without-password|prohibit-password)$' "$tmp/test" &&
        grep -Fxq 'pubkeyauthentication yes' "$tmp/test" &&
        grep -Fxq 'authenticationmethods publickey' "$tmp/test" &&
        grep -Fxq "authorizedkeysfile $key $paths" "$tmp/test" ||
        die "已有 SSH 规则冲突，未修改配置"
    ;;
undo)
    grep -Fxq "$begin" "$cfg" || die "没有找到脚本配置"
    grep -Fxq "$end" "$cfg" || die "配置块不完整"
    sed "/^$begin$/,/^$end$/d" "$cfg" > "$tmp/new"
    ;;
*) die "用法：sudo bash root.sh [enable|undo]" ;;
esac
sshd -t -f "$tmp/new"
backup=$(mktemp /etc/ssh/sshd_config.backup.XXXXXXXX)
cp -p "$cfg" "$backup"
echo "本次修改前的备份：$backup"
cp -p "$cfg" "$tmp/original"
if [[ -f $tmp/pub ]]; then
    added=1
    install -o root -g root -m 600 "$tmp/pub" "$key"
fi
changed=1
mv -f "$tmp/new" "$cfg"
sshd -t
systemctl reload ssh
changed=0
added=0
if [[ ${1:-enable} == undo ]]; then
    rm -f "$key"
    echo "已撤销脚本添加的授权。"
else
    echo "已加载配置。保留 admin 会话，在电脑新窗口用原私钥连接 root 验证。"
fi
