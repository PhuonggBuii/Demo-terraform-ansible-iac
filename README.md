# Terraform + Ansible IaC Demo (VirtualBox, Ubuntu 24.04)

Project demo môn Infrastructure as Code: dùng **Terraform** để bootstrap
SSH trust + sinh inventory, và **Ansible** để cấu hình hệ thống + triển
khai dịch vụ demo trên một lab 2 máy ảo VirtualBox.

> Toàn bộ lệnh/IP ví dụ trong README này dùng placeholder
> (`<NODE0_IP>`, `<NODE1_IP>`, `<user>`) — bạn tự thay bằng giá trị thật
> của máy bạn. Xem mục 14 để biết IP môi trường thực nghiệm gốc đã dùng
> khi xây dựng project này.

## Mục lục

1. [Giới thiệu & mục tiêu](#1-giới-thiệu--mục-tiêu)
2. [Công nghệ sử dụng](#2-công-nghệ-sử-dụng)
3. [Kiến trúc hệ thống](#3-kiến-trúc-hệ-thống)
4. [Vai trò của Terraform và Ansible](#4-vai-trò-của-terraform-và-ansible)
5. [Yêu cầu môi trường](#5-yêu-cầu-môi-trường)
6. [Chuẩn bị 2 VM Ubuntu trên VirtualBox](#6-chuẩn-bị-2-vm-ubuntu-trên-virtualbox)
7. [Cấu hình IP, SSH, tài khoản](#7-cấu-hình-ip-ssh-tài-khoản)
8. [Clone repository](#8-clone-repository)
9. [Cấu hình terraform.tfvars](#9-cấu-hình-terraformtfvars)
10. [Triển khai từng bước](#10-triển-khai-từng-bước)
11. [Kiểm tra nginx, UFW, fail2ban, idempotency](#11-kiểm-tra-nginx-ufw-fail2ban-idempotency)
12. [Chạy smoke test](#12-chạy-smoke-test)
13. [Xử lý sự cố](#13-xử-lý-sự-cố)
14. [Kết quả thực nghiệm & giới hạn](#14-kết-quả-thực-nghiệm--giới-hạn)

---

## 1. Giới thiệu & mục tiêu

Lab gồm 2 VM VirtualBox chạy Ubuntu Server 24.04: **Node 0 (Control)** và
**Node 1 (Managed)**. Mục tiêu: chứng minh một quy trình IaC chạy được
thật — có thể triển khai lại, kiểm thử, và tái tạo từ đầu — bằng cách kết
hợp Terraform (bootstrap trust + inventory) và Ansible (configuration
management).

## 2. Công nghệ sử dụng

- **Terraform** ≥ 1.9 (provider `tls`, `local`, `null`)
- **Ansible-core** (collection `community.general`)
- **SSH (ED25519)**
- **VirtualBox** 7.x, **Ubuntu Server 24.04 LTS**
- Dịch vụ demo: **nginx**, bảo mật: **UFW**, **fail2ban**

## 3. Kiến trúc hệ thống

```mermaid
flowchart LR
    subgraph N0["Node 0 - Control Node (Ubuntu 24.04)"]
        TF[Terraform]
        ANS[Ansible]
        KEY["generated/ansible_ed25519 (private key)"]
    end
    subgraph N1["Node 1 - Managed Node (Ubuntu 24.04)"]
        SSHD[sshd]
        NGX[nginx demo site]
        UFW[ufw + fail2ban]
    end
    TF -- "1. sinh SSH keypair\n2. render inventory\n3. remote-exec: verify SSH" --> SSHD
    ANS -- "4. ansible-playbook site.yml\n(common, security, webserver)" --> SSHD
    SSHD --> NGX
    SSHD --> UFW
```

Node 0 và Node 1 là 2 VM VirtualBox **được tạo thủ công** (không phải do
Terraform provision) — xem mục 6 và mục 4 để hiểu vì sao.

## 4. Vai trò của Terraform và Ansible

**Terraform không tạo/quản lý vòng đời VM VirtualBox.** Hai VM đã được
tạo sẵn bằng tay. Các Terraform provider VirtualBox cộng đồng (ví dụ
`terra-farm/terraform-provider-virtualbox`) đã ngừng bảo trì từ ~2020,
không tương thích VirtualBox 7.x/Ubuntu 24.04. Vì vậy Terraform trong
project này đảm nhận đúng phần ổn định và có giá trị thật trên một lab
on-prem đã có sẵn máy:

- Sinh SSH keypair (provider `tls`) dùng riêng cho Ansible.
- Render Ansible inventory động từ biến (provider `local`) — single
  source of truth cho topology (IP, user, đường dẫn key).
- Xác thực kết nối SSH tới Managed Node (provider `null` +
  `remote-exec`) trước khi cho phép Ansible chạy.
- (Tuỳ chọn, mặc định tắt) Tự động gọi `ansible-playbook` sau khi infra
  đã sẵn sàng (`run_ansible_on_apply = true`).

**Ansible** đảm nhận toàn bộ configuration management: cập nhật hệ
thống, hardening (UFW, fail2ban), và triển khai dịch vụ web demo.

## 5. Yêu cầu môi trường

- Máy host: Windows/macOS/Linux + VirtualBox 7.x.
- 2 VM Ubuntu Server 24.04 LTS, đã bật, cùng mạng, ping được nhau.
- Mỗi VM có 1 user sudo (tạo lúc cài Ubuntu Server), tạm thời cho phép
  đăng nhập SSH bằng **password** (dùng 1 lần để cấp quyền SSH key).
- Trên Node 0 sẽ cài: Terraform ≥1.9, Ansible-core, git, openssh-client
  (script `scripts/00-control-node-setup.sh` tự làm việc này).

## 6. Chuẩn bị 2 VM Ubuntu trên VirtualBox

1. Tạo 2 VM trong VirtualBox, mỗi VM: Ubuntu Server 24.04 LTS, ≥1 vCPU,
   ≥1GB RAM, ≥10GB disk.
2. Network Adapter: chọn **Bridged Adapter** (VM lấy IP trên cùng LAN
   với host, dễ demo/truy cập) hoặc **Host-only Adapter** (mạng riêng
   giữa host và VM). Cả 2 VM phải cùng chế độ mạng để thấy nhau.
3. Cài Ubuntu Server 24.04 trên cả 2 VM, tạo 1 user có quyền sudo ở mỗi
   VM (có thể dùng username giống nhau cho tiện, không bắt buộc).
4. Khởi động cả 2 VM, xác nhận ping được nhau và ping được từ máy host.

## 7. Cấu hình IP, SSH, tài khoản

Lấy IP hiện tại — chạy trên **từng VM**:
```bash
hostname -I
```

Xác nhận SSH hoạt động và cho phép password login (để chạy `ssh-copy-id`
1 lần sau này) — chạy trên **Node 0**, thử SSH sang Node 1:
```bash
ssh <user>@<NODE1_IP>
```
Nếu bị từ chối publickey/password, kiểm tra `PasswordAuthentication yes`
trong `/etc/ssh/sshd_config` trên Node 1 rồi `sudo systemctl restart ssh`.

## 8. Clone repository

Chạy trên **Node 0** (hoặc máy bạn sẽ dùng làm Control Node):
```bash
git clone https://github.com/PhuonggBuii/Demo-terraform-ansible-iac.git
cd Demo-terraform-ansible-iac
chmod +x scripts/*.sh
```

> Nếu copy project qua `scp` từ Windows thay vì `git clone`, thư mục có
> thể bị giữ bit permission world-writable, khiến Ansible bỏ qua
> `ansible.cfg`. Nếu gặp lỗi `role 'common' was not found`, chạy:
> `chmod -R go-w ~/Demo-terraform-ansible-iac`. `git clone` không gặp
> vấn đề này.

## 9. Cấu hình terraform.tfvars

```bash
cp terraform/terraform.tfvars.example terraform/terraform.tfvars
nano terraform/terraform.tfvars
```
Điền `control_node_ip`, `control_node_user`, `managed_node_ip`,
`managed_node_user` đúng với IP/user thật của bạn (mục 7). File này
**không được commit** (đã có trong `.gitignore`).

## 10. Triển khai từng bước

Tất cả chạy trên **Node 0**, trong thư mục project:

```bash
# 10.1 Cài Terraform + Ansible trên Node 0
./scripts/00-control-node-setup.sh

# 10.2 Sinh SSH keypair + inventory, thử xác thực kết nối tới Node 1
./scripts/01-terraform-bootstrap.sh
# Nếu FAIL ở null_resource.verify_ssh_managed (key chưa được cấp quyền) -> bước 10.3

# 10.3 Cấp quyền public key sinh ra cho Node 1 (nhập password SSH 1 lần)
./scripts/02-copy-ssh-key-to-managed.sh <managed_ip> <managed_user>

# 10.4 Re-apply để xác nhận SSH đã dùng key (không cần password nữa)
./scripts/01-terraform-bootstrap.sh

# 10.5 Chạy Ansible: cấu hình + cài nginx demo trên Node 1
cd ansible
ansible-playbook playbooks/site.yml --ask-become-pass
```

`--ask-become-pass` hỏi password sudo của user trên Node 1 (cần nếu user
đó không có NOPASSWD sudo — trường hợp phổ biến với user tạo lúc cài
Ubuntu Server). Password chỉ dùng trong phiên chạy, không lưu lại.

Sau khi đã xác nhận SSH key-based login ổn định lâu dài, **có thể** bật
hardening SSH (tắt password login) bằng cách đặt `harden_ssh: true`
trong `ansible/group_vars/all.yml` rồi chạy lại playbook. **Không nên
bật nếu chưa chắc chắn**, vì sẽ tự khoá đường password login vào Node 1.

Dọn dẹp/tái tạo lại từ đầu (chỉ xoá SSH keypair + inventory do Terraform
sinh ra, **không** xoá VM):
```bash
cd terraform && terraform destroy
```

## 11. Kiểm tra nginx, UFW, fail2ban, idempotency

```bash
# Trang demo nginx
curl http://<managed_ip>/
# hoặc mở http://<managed_ip>/ trên trình duyệt

# UFW + fail2ban trên Node 1
ssh -t <user>@<managed_ip> "sudo ufw status && sudo systemctl is-active fail2ban"

# Idempotency: chạy lại playbook, kỳ vọng changed=0
cd ansible
ansible-playbook playbooks/site.yml --ask-become-pass
```

## 12. Chạy smoke test

```bash
cd ~/Demo-terraform-ansible-iac
./scripts/03-smoke-test.sh
```
Script: `ansible ping` (không cần sudo) → `ansible-playbook --check --diff`
(dry-run, sẽ hỏi password sudo) → `curl` trang demo.

## 13. Xử lý sự cố

| Lỗi | Nguyên nhân | Cách khắc phục |
|---|---|---|
| `ERROR! the role 'common' was not found` + warning "world writable directory" | Copy project bằng `scp` từ Windows giữ bit permission `777`, Ansible từ chối đọc `ansible.cfg` | `chmod -R go-w ~/Demo-terraform-ansible-iac` (không xảy ra nếu dùng `git clone`) |
| `Missing sudo password` | User trên Managed Node cần password khi `become` (không có NOPASSWD) | Thêm `--ask-become-pass` vào lệnh `ansible-playbook`; với lệnh `ansible ... -m ping` không cần quyền root, có thể thêm `-e ansible_become=false` để bỏ qua |
| Task deploy web luôn báo `changed` dù chạy nhiều lần | Template nhúng giá trị đổi theo thời gian thực (ví dụ timestamp) | Dự án hiện tại đã dùng các fact ổn định (`ansible_kernel`, IP, OS) — nếu tự sửa template, tránh nhúng giá trị luôn thay đổi |
| `null_resource.verify_ssh_managed` fail: `no route to host` / `Permission denied` | IP sai, VM chưa bật, hoặc public key chưa được cấp quyền trên Managed Node | Kiểm tra `terraform.tfvars`, chạy lại `scripts/02-copy-ssh-key-to-managed.sh` |
| IP của VM đổi (DHCP) | `UNREACHABLE!` khi chạy Ansible | `hostname -I` trên VM đó, cập nhật `terraform.tfvars`, `terraform apply` lại |
| Trình duyệt trên host không mở được trang demo | Host và VM không cùng mạng (Bridged/Host-only) | Thử `curl` trực tiếp từ Node 0 trước; kiểm tra lại Network Adapter của VM trong VirtualBox |

Chi tiết đầy đủ hơn (kèm lệnh từng bước cho buổi bảo vệ/demo) xem tại
[doc/DEMO_GUIDE.md](doc/DEMO_GUIDE.md).

## 14. Kết quả thực nghiệm & giới hạn

**Đã kiểm thử thật** trên 2 VM VirtualBox trong môi trường thực nghiệm
ban đầu (Node 0 = `192.168.1.160`, Node 1 = `192.168.1.178`, mạng Bridged
trên LAN riêng của tác giả — **đây chỉ là ví dụ của môi trường gốc, không
phải IP bắt buộc**; bạn dùng IP thật của VM bạn theo mục 7):

- `terraform init/plan/apply`: pass; SSH trust bootstrap hoạt động đúng.
- `ansible-playbook playbooks/site.yml`: 16 task, `failed=0`; nginx +
  UFW + fail2ban lên thành công trên Managed Node.
- Idempotency: chạy lại lần 2 → `ok=15 changed=0 failed=0 skipped=1`.
- `scripts/03-smoke-test.sh`: ping + dry-run + curl đều pass.
- 4 lỗi thực tế gặp trong quá trình triển khai/demo đã được ghi lại và
  xử lý — xem bảng mục 13 và chi tiết trong
  [doc/DEMO_GUIDE.md](doc/DEMO_GUIDE.md).

**Giới hạn của project:**
- Terraform không provision VM VirtualBox — 2 VM phải được tạo thủ công
  trước (lý do: không có provider VirtualBox nào còn bảo trì tốt, xem
  mục 4). Phạm vi Terraform: SSH keypair, inventory, kiểm tra kết nối.
- Mặc định `harden_ssh: false` — chưa tắt SSH password login, vì cần
  người dùng tự xác nhận key-based SSH ổn định trước khi bật (tránh tự
  khoá truy cập). Đây là lựa chọn an toàn có chủ đích, không phải thiếu
  sót.
- Đã test trên 1 cặp VM/1 mạng LAN; chưa test với NAT Network nhiều VM
  hoặc nhiều Managed Node.
