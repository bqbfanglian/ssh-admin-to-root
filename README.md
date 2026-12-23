# AWS 光帆 Debian 用原来的密钥登录 root

## 1. 在 admin 窗口粘贴下面这行，按回车

**无需选密钥。** 脚本会把 admin 的全部公钥复制给 root。如果别人也有对应的私钥，他们也可能以 root 身份登录。

```bash
curl -fsSL https://raw.githubusercontent.com/bqbfanglian/ssh-admin-to-root/main/root.sh -o ~/root.sh && sudo bash ~/root.sh
```

## 2. 新开窗口登录 root

**先别关 admin 窗口。** 在 SSH 客户端里复制原来的连接，只把用户名从 `admin` 改成 `root`。IP、端口和私钥都不用改。

连接后输入 `whoami`，显示 `root` 就成功了。以后仍然可以用 `admin` 登录。

以后增删了 admin 的密钥，重新运行第 1 步就能更新这份副本。原有的 root 密钥文件不会被覆盖。

<details>
<summary>怎么撤销？</summary>

在 admin 窗口运行下面的命令，撤销脚本添加的全部授权。

```bash
sudo bash ~/root.sh undo
```

</details>
