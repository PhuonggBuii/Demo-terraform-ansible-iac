# Hướng dẫn Demo — Infrastructure as Code với Terraform và Ansible

Tài liệu này bám sát trạng thái thực tế của project (đã chạy thành công
trên 2 VM thật — xem [README.md](../README.md) mục 14 "Kết quả thực
nghiệm"). Các giá trị cụ thể dùng trong tài liệu — Node 0 = `192.168.1.160`,
Node 1 = `192.168.1.178`, user SSH = `phuong` — là IP/user của **môi
trường thực nghiệm gốc** khi xây dựng và kiểm thử project, **không phải
giá trị bắt buộc**. Khi demo trên VM của bạn, thay bằng IP/user thật
tương ứng (lấy bằng `hostname -I` trên từng VM — xem README mục 7).

> **Lưu ý tên thư mục:** lần chạy thực tế ghi lại trong tài liệu này dùng
> thư mục `~/terraform-ansible-iac` (copy qua `scp`). Nếu bạn `git clone`
> theo README mục 8, thư mục sẽ tên `~/Demo-terraform-ansible-iac`. Thay
> tên thư mục trong các lệnh dưới đây cho khớp với cách bạn lấy project —
> nội dung bên trong giống nhau, chỉ khác tên thư mục gốc.

---

## 1. Mục tiêu demo

**Bài toán:** Tự động hoá việc khởi tạo trust (SSH) và cấu hình hệ thống
cho một lab 2 máy ảo VirtualBox bằng phương pháp Infrastructure as Code,
thay vì làm tay (gõ lệnh SSH, cài package, sửa file config trực tiếp).

**Công nghệ:**
- **Terraform** — quản lý hạ tầng logic: sinh SSH keypair, render Ansible
  inventory, xác thực kết nối SSH tới Managed Node.
- **Ansible** — configuration management: cài package, hardening (UFW,
  fail2ban), triển khai dịch vụ web demo (nginx).
- **SSH (ED25519)** — cơ chế trust giữa Control Node và Managed Node.

**Kiến trúc 2 VM:**

```
Node 0 (Control, 192.168.1.160)  --SSH-->  Node 1 (Managed, 192.168.1.178)
   Terraform (sinh key + inventory)             nginx + UFW + fail2ban
   Ansible   (apply playbooks)
```

**Vai trò rõ ràng (quan trọng, tránh hiểu nhầm khi hỏi/đáp):**
- Terraform **không tạo VM** — 2 VM VirtualBox được tạo bằng tay trước đó.
  Terraform chỉ quản lý lớp "trust & inventory": SSH keypair, file
  inventory, và một bước kiểm tra kết nối SSH (xem README mục 4, "Vai
  trò của Terraform và Ansible").
- Ansible làm toàn bộ phần cấu hình hệ thống và cài dịch vụ trên Managed
  Node.

---

## 2. Chuẩn bị trước demo

### Checklist

- [ ] Node 0 và Node 1 đã khởi động trong VirtualBox, trạng thái Running.
- [ ] Hai VM ping được nhau và ping được từ máy Windows (cùng mạng).
- [ ] Đã xác nhận IP hiện tại của 2 VM bằng `hostname -I` (IP có thể đổi
      nếu dùng DHCP — nếu đổi phải cập nhật `terraform/terraform.tfvars`).
- [ ] Terraform và Ansible đã cài trên Node 0 (`terraform -version`,
      `ansible --version`).
- [ ] File `terraform/terraform.tfvars` tồn tại trên Node 0 và đúng IP/user
      thật (không phải file `.example`).
- [ ] SSH key do Terraform sinh (`terraform/generated/ansible_ed25519`) đã
      được cấp quyền (authorized) trên Node 1 — tức bước
      `null_resource.verify_ssh_managed` đã pass ở lần apply gần nhất.
- [ ] `ansible/group_vars/all.yml` đang có `harden_ssh: false` (xem mục 7 —
      **không đổi sang `true` trong buổi demo**).
- [ ] Có 1 cửa sổ terminal SSH sẵn vào Node 0, và trình duyệt trên Windows
      để mở `http://192.168.1.178/`.

### Lệnh kiểm tra nhanh (chạy trên Node 0, trong `~/terraform-ansible-iac`)

```bash
terraform -version
ansible --version
cat terraform/terraform.tfvars
ls -la terraform/generated/
```

---

## 3. Quy trình demo chi tiết

| Bước | Nội dung |
|---|---|
| 1 | Giới thiệu kiến trúc 2 VM, vai trò Terraform/Ansible |
| 2 | Kiểm tra Terraform và cấu hình (`terraform.tfvars`, provider) |
| 3 | `terraform init` / `plan` / `apply` |
| 4 | Giải thích SSH key bootstrap và inventory sinh ra |
| 5 | Chạy Ansible playbook `site.yml` |
| 6 | Mở trình duyệt kiểm tra nginx trên Node 1 |
| 7 | Kiểm tra UFW và fail2ban trên Node 1 |
| 8 | Chạy lại Ansible lần 2 để chứng minh idempotency (`changed=0`) |
| 9 | Chạy smoke test (nếu đã cấu hình NOPASSWD sudo) |

Chi tiết lệnh của từng bước nằm ở mục 4; lời dẫn thuyết trình nằm ở mục 5.

---

## 4. Lệnh thực hiện

Ký hiệu nơi chạy: 🪟 Windows PowerShell · 🖥️ Node 0 (Control) · 🎯 Node 1
(Managed, thường chạy gián tiếp qua `ssh` từ Node 0).

### Bảng tổng hợp lệnh

| # | Nơi chạy | Thư mục | Lệnh | Mục đích / Kết quả mong đợi |
|---|---|---|---|---|
| 1 | 🖥️ Node 0 | `~/terraform-ansible-iac` | `terraform -version && ansible --version` | Xác nhận công cụ đã cài. In ra version Terraform ≥1.9, Ansible-core. |
| 2 | 🖥️ Node 0 | `~/terraform-ansible-iac` | `cat terraform/terraform.tfvars` | Soi lại IP/user đang khai báo: `control_node_ip=192.168.1.160`, `managed_node_ip=192.168.1.178`, user `phuong`. |
| 3 | 🖥️ Node 0 | `~/terraform-ansible-iac/terraform` | `terraform init` | Khởi tạo lại provider (`tls`, `local`, `null`) nếu cần. Idempotent — nếu đã init, in "Terraform has been successfully initialized!". |
| 4 | 🖥️ Node 0 | `~/terraform-ansible-iac/terraform` | `terraform plan` | Xem trước thay đổi. Vì hạ tầng đã apply thành công trước đó và tfvars không đổi, kỳ vọng: `No changes. Your infrastructure matches the configuration.` |
| 5 | 🖥️ Node 0 | `~/terraform-ansible-iac/terraform` | `terraform apply -auto-approve` (hoặc dùng `../scripts/01-terraform-bootstrap.sh`) | Áp dụng cấu hình: sinh/giữ SSH keypair, render inventory, chạy `remote-exec` xác thực SSH tới Node 1. Kỳ vọng: `Apply complete!` không lỗi (SSH key đã được authorize từ trước). |
| 6 | 🖥️ Node 0 | `~/terraform-ansible-iac/terraform` | `cat generated/ansible_ed25519.pub` | Xem public key Terraform đã sinh — dùng để giải thích cơ chế trust. **Không** `cat` private key trên màn hình demo. |
| 7 | 🖥️ Node 0 | `~/terraform-ansible-iac/ansible` | `cat inventory/hosts.ini` | Xem inventory được Terraform render tự động: group `control`, `managed`, biến `ansible_ssh_private_key_file` là đường dẫn tuyệt đối tới key ở bước 6. |
| 8 | 🖥️ Node 0 | `~/terraform-ansible-iac/ansible` | `ansible-playbook playbooks/site.yml --ask-become-pass` | Chạy 3 role `common` → `security` → `webserver` lên Node 1. Nhập password sudo của `phuong` khi được hỏi. Kỳ vọng: `PLAY RECAP ... failed=0`. |
| 9 | 🪟 Windows (hoặc 🖥️ Node 0) | — | Mở `http://192.168.1.178/` trên trình duyệt (hoặc `curl http://192.168.1.178/` trên Node 0) | Thấy trang demo nginx: tiêu đề "Terraform + Ansible IaC Demo", hostname `managed-node`, IP `192.168.1.178`, OS `Ubuntu 24.04`, Kernel. |
| 10 | 🖥️ Node 0 (SSH vào Node 1) | — | `ssh -t phuong@192.168.1.178 "sudo ufw status && sudo systemctl is-active fail2ban"` | Xác nhận UFW `active` (cho phép 22, 80, default deny) và fail2ban `active`. |
| 11 | 🖥️ Node 0 | `~/terraform-ansible-iac/ansible` | `ansible-playbook playbooks/site.yml --ask-become-pass` (chạy lại) | Chứng minh **idempotency**: lần này kỳ vọng `ok=15 changed=0 ... failed=0 skipped=1` (task hardening SSH `skipped` vì `harden_ssh=false`). |
| 12 (tuỳ chọn) | 🖥️ Node 0 | `~/terraform-ansible-iac` | `./scripts/03-smoke-test.sh` | Chạy gộp: ping → dry-run `--check --diff` → curl. Script sẽ hỏi password sudo (`SUDO password:`) khi chạy bước dry-run — nhập password của `phuong` trên Node 1. |

> Lệnh ở bước 5 và script `scripts/01-terraform-bootstrap.sh` tương đương
> nhau — script chỉ gói `terraform init` + `terraform apply -auto-approve`
> lại cho gọn (xem [scripts/01-terraform-bootstrap.sh](../scripts/01-terraform-bootstrap.sh)).

---

## 5. Kịch bản thuyết trình

**Bước 1 — Giới thiệu kiến trúc**
> "Lab này có 2 máy ảo VirtualBox: Node 0 là Control Node, Node 1 là
> Managed Node. Chúng tôi dùng Terraform để quản lý phần hạ tầng logic —
> cụ thể là SSH trust và inventory — và dùng Ansible để cấu hình toàn bộ
> hệ thống trên Managed Node. Đây là mô hình IaC chuẩn: khai báo trạng
> thái mong muốn bằng code, công cụ tự áp dụng và tự kiểm tra lại được."

**Bước 2 — Kiểm tra Terraform và cấu hình**
> "Trước khi chạy, chúng tôi xem lại file `terraform.tfvars` — đây là nơi
> khai báo IP và user của 2 node. Tách biệt IP thật khỏi code (file này
> không commit vào Git) là thực hành chuẩn của IaC: code dùng chung,
> biến môi trường riêng cho từng lần triển khai."

**Bước 3 — `terraform init` / `plan` / `apply`**
> "`init` tải provider — ở đây là `tls`, `local`, `null`, không phải
> provider ảo hoá, vì 2 VM đã được tạo tay sẵn. `plan` cho xem trước thay
> đổi mà không áp dụng gì — đây là cách Terraform đảm bảo an toàn, biết
> trước điều gì sẽ xảy ra. Vì hạ tầng đã ổn định từ trước, `plan` sẽ báo
> 'No changes' — chính Terraform cũng idempotent. `apply` áp dụng thật:
> sinh SSH keypair, ghi file inventory, và thử SSH vào Node 1 để xác nhận
> trust đã có."

**Bước 4 — SSH key bootstrap và inventory**
> "Khoá riêng (private key) không bao giờ rời khỏi Node 0 và không hiển
> thị ra màn hình. Khoá công khai (public key) đã được cấp quyền
> (authorized) trên Node 1 từ trước — đây là cơ chế xác thực không cần
> password. File inventory được Terraform **sinh tự động** từ biến, nên
> không ai phải gõ tay IP hay đường dẫn key — giảm sai sót."

**Bước 5 — Chạy Ansible playbook**
> "`ansible-playbook playbooks/site.yml` áp 3 role lên Node 1 theo thứ
> tự: `common` (cập nhật hệ thống, múi giờ, NTP), `security` (UFW,
> fail2ban), `webserver` (cài nginx và trang demo). Mỗi role là một đơn
> vị cấu hình độc lập, có thể tái sử dụng."

**Bước 6 — Kiểm tra nginx qua trình duyệt**
> "Đây là bằng chứng Ansible đã chạy thật trên máy thật — không phải mô
> phỏng. Trang này được render bởi Jinja2 template, lấy dữ liệu trực
> tiếp từ `ansible_facts` của Node 1."

**Bước 7 — UFW và fail2ban**
> "UFW đang chặn mọi cổng trừ 22 (SSH) và 80 (web) — nguyên tắc least
> privilege. fail2ban giám sát log SSH để tự khoá IP brute-force."

**Bước 8 — Chạy lại để chứng minh idempotency**
> "Đây là điểm quan trọng nhất của IaC: chạy lại playbook lần hai, hệ
> thống đã ở đúng trạng thái mong muốn nên **không có gì thay đổi**
> (`changed=0`). Idempotency nghĩa là: dù chạy 1 lần hay 100 lần, kết quả
> cuối cùng giống nhau, không tạo tác dụng phụ tích lũy."

---

## 6. Xử lý sự cố

### 6.1 Các lỗi thực tế đã gặp khi triển khai (README mục 14)

| # | Lỗi | Nguyên nhân | Cách khắc phục |
|---|---|---|---|
| 1 | `ansible-playbook` báo "world writable directory", sau đó `ERROR! the role 'common' was not found` | `scp` từ Windows giữ bit permission `777` trên thư mục `ansible/`; Ansible từ chối đọc `ansible.cfg` trong thư mục world-writable (lý do an toàn) → mất `roles_path`/`inventory` | `chmod -R go-w ~/terraform-ansible-iac` ngay sau khi copy project sang Node 0 |
| 2 | `fatal: [managed-node]: FAILED! => msg: Missing sudo password` | User `phuong` cần password khi `become` (sudo), Ansible chưa có password đó | Thêm `--ask-become-pass` vào lệnh `ansible-playbook` |
| 3 | Task "Deploy demo index page" luôn báo `changed`, dù chạy nhiều lần liên tiếp | Template `index.html.j2` nhúng `{{ ansible_date_time.iso8601 }}` — giá trị này đổi mỗi lần render, phá idempotency | Đã sửa trong code: bỏ timestamp động, dùng `{{ ansible_kernel }}` (ổn định) — **lỗi này đã được khắc phục, không còn tái diễn trong demo hiện tại** |
| 4 | `scripts/03-smoke-test.sh` báo `Missing sudo password` — cả ở bước `ansible ... -m ping` (không chỉ ở bước playbook) | `ansible.cfg` đặt `become = True` toàn cục nên mọi lệnh, kể cả module `ping` không cần quyền root, vẫn bị đòi sudo | Đã sửa trong script (không đổi `ansible.cfg`): bước ping thêm `-e ansible_become=false` (tắt become riêng cho lệnh đó); bước `--check --diff` thêm `--ask-become-pass` (hỏi password tương tác, không hardcode) — **đã khắc phục, kiểm chứng lại `ok=15 changed=0 failed=0`** |

### 6.2 Các sự cố có thể gặp trong buổi demo và cách xử lý

| Sự cố | Dấu hiệu | Xử lý |
|---|---|---|
| IP của VM đổi (DHCP) | `ansible-playbook` báo `UNREACHABLE! ... No route to host` hoặc `Connection timed out` | Chạy `hostname -I` trên VM đó, cập nhật lại `terraform/terraform.tfvars`, chạy lại `./scripts/01-terraform-bootstrap.sh` |
| 2 VM không ping được nhau / không ping được từ Windows | `ping` timeout | Kiểm tra Network Adapter của VM trong VirtualBox (phải cùng chế độ mạng — Bridged/Host-only — và VM đang Running) |
| `scripts/03-smoke-test.sh` báo `Missing sudo password` | (Đã khắc phục — xem sự cố thực tế #4 ở trên) Script hiện tại đã có `-e ansible_become=false` ở bước ping và `--ask-become-pass` ở bước playbook | Nếu vẫn gặp lỗi này, kiểm tra script đang dùng có đúng bản mới nhất: chạy `grep -n "ansible_become=false" scripts/03-smoke-test.sh` và `grep -n "ask-become-pass" scripts/03-smoke-test.sh`, mỗi lệnh phải ra 1 dòng |
| Trình duyệt Windows không mở được `http://192.168.1.178/` nhưng `curl` trên Node 0 lại được | Windows không cùng mạng LAN với VM (ví dụ VM đặt NAT riêng) | Thử `curl http://192.168.1.178/` trực tiếp từ PowerShell trên Windows trước; nếu cũng lỗi, kiểm tra chế độ mạng VirtualBox của Node 1 |
| `terraform apply` lại báo lỗi `null_resource.verify_ssh_managed` | Khoá SSH bị mất quyền trên Node 1 (ví dụ `authorized_keys` bị ghi đè) | Chạy lại `./scripts/02-copy-ssh-key-to-managed.sh 192.168.1.178 phuong` rồi `./scripts/01-terraform-bootstrap.sh` |
| Port 80 đã bị chiếm trước khi cài nginx | Task "Ensure nginx is enabled and running" fail hoặc trang không load | Trên Node 1, chạy `sudo ss -tlnp` và tìm dòng có `:80` để biết service nào đang chiếm cổng |

---

## 7. Kết thúc demo

**Kết quả đạt được:**
- Terraform sinh SSH keypair (ED25519), render Ansible inventory, và xác
  thực kết nối SSH tới Managed Node — toàn bộ qua `terraform apply`,
  idempotent (plan lần 2 báo "No changes").
- Ansible cấu hình Node 1 qua 3 role (`common`, `security`, `webserver`):
  cập nhật hệ thống, UFW + fail2ban, triển khai nginx với trang demo.
- Idempotency được chứng minh thực tế: chạy lại `ansible-playbook
  playbooks/site.yml` cho kết quả `changed=0`.
- Dịch vụ web demo chạy thật, truy cập được qua `http://192.168.1.178/`.

**Phạm vi (nói rõ khi được hỏi, tránh hiểu nhầm):**
- Terraform **không** tạo/quản lý vòng đời VM VirtualBox. Phạm vi của
  Terraform trong project này là: sinh SSH keypair, render inventory, và
  kiểm tra kết nối SSH tới Managed Node.
- 2 VM VirtualBox được tạo **thủ công** trước khi chạy Terraform/Ansible.
- Lý do: không có Terraform provider VirtualBox nào còn được bảo trì và
  tương thích VirtualBox 7.x/Ubuntu 24.04 (xem README mục 4).

**Lưu ý khi kết thúc demo:**
- **Không** đặt `harden_ssh: true` trong `ansible/group_vars/all.yml`
  (tắt SSH password login) nếu chưa xác nhận SSH key-based login ổn
  định lâu dài — rủi ro tự khoá quyền truy cập Node 1 nếu key có vấn đề.
  Giữ nguyên `harden_ssh: false` cho mục đích demo.
- Không chạy `terraform destroy` trong buổi demo (xoá SSH key + inventory
  đã sinh, cần làm lại từ bước cấp quyền key) — chỉ dùng khi thực sự cần
  dọn dẹp/tái tạo lại (xem README mục 10).
