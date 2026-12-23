# AWS 光帆 Debian 用原来的密钥登录 root

## 1. 在 admin 窗口复制运行

```bash
curl -fsSL https://raw.githubusercontent.com/bqbfanglian/ssh-admin-to-root/main/root.sh -o ~/root.sh && sudo bash ~/root.sh
```

脚本会列出密钥。**如果只有一把，确认是你自己的后，输入 `1` 并回车。** 如果有多把，选你平时登录 admin 用的那把。不确定就直接回车取消。

## 2. 新开窗口登录 root

**先别关 admin 窗口。** 在 SSH 客户端里复制原来的连接，只把用户名从 `admin` 改成 `root`。IP、端口和私钥都不用改。

连接后输入 `whoami`，显示 `root` 就成功了。以后仍然可以用 `admin` 登录。

<details>
<summary>有多把密钥，怎么认出自己的？</summary>

在自己电脑的私钥目录打开终端，把文件名换成你的私钥文件名，运行下面的命令。

```bash
ssh-keygen -y -f "./Lightsail.pem" | ssh-keygen -lf -
```

在 admin 窗口里找到 `SHA256:...` 完全相同的那一行，输入对应编号。不要上传私钥。

</details>

<details>
<summary>怎么撤销？</summary>

在 admin 窗口运行下面的命令。

```bash
sudo bash ~/root.sh undo
```

</details>
