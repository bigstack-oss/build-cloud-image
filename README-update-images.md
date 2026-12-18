# update-amphora.sh / update-manila.sh

離線更新 OpenStack 服務用 qcow2 image 的兩支腳本。共通行為:

- **不修改輸入檔**,輸出新 image(預設 `<in>-updated.qcow2`),輸出檔已存在則中止。
- 用 libguestfs(`virt-customize` / `virt-sparsify`)在 host 上改 image,不需開 VM。
- 目標 image 不含任何建好的使用者帳號。
- 建置 log 寫到 `<out>.log`,內含更新前完整套件清單與更新前後差異。
- 結束前驗證(DNS / apt 設定已還原、必要套件與檔案存在),最後 `virt-sparsify --compress` 縮小。
- 建置期間暫時改 DNS / apt 來源,結束後還原,image 內不留痕跡。

環境需求:root、libguestfs-tools(manila 需 guestfs-tools)、host 可連外網(libguestfs appliance 使用 host 網路)。

環境變數:

| 變數 | 預設 | 適用 | 說明 |
|------|------|------|------|
| `DNS` | `8.8.8.8` | 兩者 | 建置期間 guest 使用的 nameserver |
| `SIZE` | `10G` | 兩者 | image 虛擬大小下限;已大於等於則不縮放 |
| `MIRROR` | `http://archive.ubuntu.com/ubuntu` | manila | 建置期間 apt 來源,例如 `http://tw.archive.ubuntu.com/ubuntu` |
| `TMPDIR` | `/var/tmp` | manila | 工作目錄位置(需足夠空間放一份 image) |

---

## update-amphora.sh

更新 Octavia amphora image(Ubuntu + haproxy)。

```bash
./update-amphora.sh amphora-x64-haproxy_epoxy.qcow2 [out.qcow2]
```

做的事:

1. 擴容到 `SIZE`(`qemu-img resize`),guest 內 `growpart` + `resize2fs` 擴 `/dev/sda1`。
2. 暫時把 `nsswitch.conf` 改成 `hosts: files dns`、`resolv.conf` 指向 `$DNS`
   (amphora 預設只有 `hosts: files`,apt 無法解析 DNS),apt 完成後還原。
3. 安裝 `linux-image-virtual`(最新 kernel)與 `qemu-guest-agent`,
   並清除舊 kernel(`linux-image-*`、`linux-modules-*`),只留最新一版。
4. 複製同目錄的 `getty@tty1.service` 到 `/etc/systemd/system/`,
   讓 console 以 cloud-init 預設使用者自動登入。
5. 清理 apt cache 與 `/tmp/builder.log`。

驗證項目:只剩一個 kernel、`nsswitch.conf` 與 `resolv.conf` 已還原、`qemu-guest-agent` 已安裝、`getty@tty1.service` 已放入。

額外需求:`getty@tty1.service` 須與腳本放在同一目錄。

---

## update-manila.sh

更新 Manila service image(Ubuntu),並加入重開機後 share 磁碟掛載與 DHCP 的修正。

```bash
./update-manila.sh /mnt/cephfs/glance/manila-service-image_epoxy.qcow2 [out.qcow2]
```

做的事:

1. 擴容到 `SIZE`:guest 內沒有 `growpart`,改在 host 用 `virt-resize --expand /dev/sda1`。
2. 暫時改 `resolv.conf`(指向 `$DNS`)與 `/etc/apt/sources.list`(指向 `$MIRROR`),
   執行 `apt-get dist-upgrade`、安裝 `qemu-guest-agent`、`autoremove`,然後還原兩者。
3. **fstab-generator**:安裝 `/usr/local/bin/fstab-generator.sh` 與
   `fstab-generator.service` / `.timer`(開機後 1 分鐘,之後每分鐘執行)。
   腳本依目前掛載的 ext4 / xfs 以 **UUID** 重寫 `/etc/fstab`,
   避免 Manila 掛載 share 磁碟後,重開機 `/dev/vdX` 名稱改變導致掛錯。
   有差異時舊 fstab 備份到 `/etc/fstab_backup/`,紀錄在 `/var/log/fstab.log`。
4. **開機 DHCP 修正**:在 `networking.service.d/dhcp-all-interfaces.conf` 加 drop-in,
   於 `networking.service` 啟動前執行 `udevadm settle` 與 `/usr/local/sbin/dhcp-all-interfaces.sh`。
   原因:dist-upgrade 重建 initramfs 後,virtio NIC 在 switch-root 前就已插入,
   DIB 的 udev rule(`dhcp-interface@<nic>`)不會被觸發,導致沒有 IP、Manila ssh 300 秒逾時。
5. 清理 apt cache 與 `/tmp/builder.log`。

驗證項目:`/dev/sda1` 已擴容、`resolv.conf` 與 `sources.list` 已還原、`qemu-guest-agent` 已安裝、
DHCP drop-in 存在、`/etc/network/interfaces` 沒有寫死的 NIC 設定
(有的話 DHCP 腳本會跳過該 NIC,腳本會中止)、`fstab-generator.timer` 已啟用、
`fstab-generator.sh` 語法正確。

---

## 輸出範例

結尾 summary 顯示:

- 實際開機 kernel 版本變化(`old -> new`)與已安裝 kernel 清單
- 套件版本變更清單(`pkg old -> new`)與變更數量
- 輸出檔路徑

## 使用後

把輸出 image 上傳到 Glance 取代舊 image(例如 `openstack image create`),
再以新 image 建立 amphora / Manila share server 驗證。
