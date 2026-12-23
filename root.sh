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
    # 用 admin 权限读取，并原样保留每条公钥的限制和注释。
    sudo -u admin -- cat /home/admin/.ssh/authorized_keys > "$tmp/pub"
    ssh-keygen -lf "$tmp/pub" >/dev/null || die "admin 没有可识别的公钥，未修改配置"
    if grep -Fxq "$begin" "$cfg"; then
        grep -Fxq "$end" "$cfg" && grep -Fq "AuthorizedKeysFile $key " "$cfg" ||
            die "已有配置不完整，请检查 $cfg"
        [[ ! -L $key && ( ! -e $key || -f $key ) ]] || die "请检查 $key"
        mv -fT "$tmp/pub" "$key"
        echo "已用 admin 当前的全部公钥更新 root 授权。"
        exit 0
    fi
    [[ ! -e $key && ! -L $key ]] || die "$key 已存在，请检查"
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
    mv -fT "$tmp/pub" "$key"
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
