# AWS 光帆 Debian 用 admin 的原密钥登录 root

适用于默认用户为 `admin`、能使用 sudo、由 systemd 管理 `ssh.service` 的 Lightsail Debian 实例。保留 admin 登录，不设置 root 密码。私钥始终留在电脑上。

**先别关掉 admin 窗口。** 选中的私钥持有人将能直接以 root 登录。建议先创建实例快照，并在光帆防火墙将 SSH 来源限制为自己的 IP。若多人共用这把密钥，请先确认都应拥有 root 权限。

## 1. 在自己电脑上确认密钥

将文件名和 IP 换成平时登录 admin 用的值。在私钥所在目录打开终端或 PowerShell。

```bash
ssh-keygen -y -f "./Lightsail.pem" | ssh-keygen -lf -
ssh -i "./Lightsail.pem" -o IdentitiesOnly=yes admin@你的公网IP
```

记下第一条输出中的 `SHA256:...` 指纹。若已用光帆网页终端登录 admin，可跳过第二条。网页终端可能使用临时密钥，请核对自己电脑上那把私钥的指纹。找不到私钥时可参考 [AWS 连接教程](https://docs.aws.amazon.com/lightsail/latest/userguide/amazon-lightsail-ssh-using-terminal.html)。

## 2. 在服务器的 admin 窗口下载并运行

复制整段。只有下载成功且文件校验通过，才会执行脚本。

```bash
cd ~ &&
curl -fsSL https://raw.githubusercontent.com/bqbfanglian/ssh-admin-to-root/ad9be50123de974a7e03d2a1b7f04cf2b7228fbb/root.sh -o root.sh &&
echo '1dc379ed118846e8a01abeab4ed3252d9f655429ee300fd1b0964c6c0915cd6e  root.sh' | sha256sum -c - &&
sudo bash root.sh
```

如果提示没有 curl，运行 `sudo apt-get update && sudo apt-get install -y curl` 后重试。

找到与第 1 步完全相同的指纹，输入左侧编号并回车。例如只有一把且指纹吻合，就输入 `1`。没有匹配项时直接回车取消。记下脚本输出的备份路径。

## 3. 在自己电脑上另开一个窗口验证

```bash
ssh -i "./Lightsail.pem" -o IdentitiesOnly=yes root@你的公网IP
whoami
```

登录后看到 `whoami` 输出 `root` 即成功。以后用同一私钥，用户名改成 root 即可。自定义端口需在 ssh 命令里加 `-p 端口号`。

## 4. 撤销或换密钥

在原 admin 窗口执行以下命令。

```bash
sudo bash ~/root.sh undo
```

撤销只移除脚本配置块和专用公钥文件，保留原有登录规则和已建立的会话。换密钥时撤销后重新运行第 2 步。脚本保存的是公钥副本，以后从 admin 删除公钥不会自动撤销 root 权限。

## 改动和排查

- 只从 `/home/admin/.ssh/authorized_keys` 选择一条普通 RSA、Ed25519 或 ECDSA 公钥。跳过带限制选项的记录。不会上传密钥。
- 将公钥写入 `/etc/ssh/lightsail-admin-root.pub`。在 `/etc/ssh/sshd_config` 末尾追加 `Match User root`，只允许公钥认证。专用文件排在原路径之前，保留原 root 文件。如果原先禁止 root 登录，原文件中的其他有效公钥也可能获得登录权限，请在运行前检查。参见 [OpenSSH 配置说明](https://man.openbsd.org/sshd_config.5)。
- 修改前备份配置，检查语法和模拟连接的有效配置，再重载 SSH。重载失败时尝试恢复。今后新增全局配置请写在第一个 Match 块之前。
- 若出现 `Permission denied (publickey)`，在 admin 窗口运行 `sudo journalctl -u ssh -n 50 --no-pager`，检查指纹、AllowUsers、DenyUsers 和来源地址限制。脚本不会解除这些限制。若连接超时，先检查公网 IP、端口和光帆防火墙。
