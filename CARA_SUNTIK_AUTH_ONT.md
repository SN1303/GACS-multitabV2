# Catatan Teknis: Injeksi Connection Request Credentials ke ONT via GenieACS

Dokumen ini mencatat mekanisme dan konfigurasi untuk mengatasi masalah autentikasi Connection Request (*Summon*) serta sinkronisasi kredensial TR-069 pada ONT (ZTE, Fiberhome, dsb).

---

## 1. Masalah & Indikasi
- **Error pada UI GenieACS:**
  > `Connection request error: Incorrect connection request credentials`
- **Penyebab:**
  Database GenieACS mencatat username / password yang tidak cocok dengan nilai yang tersimpan di memori (NVRAM) ONT. Kondisi ini umumnya terjadi saat:
  1. ONT di-reset atau diganti perangkat baru.
  2. Template konfigurasi OMCI / TR-069 dari OLT menggunakan kredensial bawaan vendor yang berbeda.
  3. Terjadi *mismatch* saat registrasi pertama kali ke ACS.

---

## 2. Prinsip Two-Way Push (Sinkronisasi Otomatis)

Saat modem *idle*, ACS tidak bisa melakukan "Summon" jika kredensial di ONT salah. Solusinya adalah memanfaatkan alur **ONT yang menghubungi ACS** (*Inform Session*):

```mermaid
sequenceDiagram
    autonumber
    participant ONT as ONT (CPE)
    participant ACS as GenieACS Server
    Note over ONT,ACS: 1. ONT Mengirim Inform (Periodic / Boot)
    ONT->>ACS: HTTP POST / Inform (0 BOOTSTRAP, 1 BOOT, 2 PERIODIC)
    ACS-->>ONT: 200 OK (InformResponse)
    Note over ACS,ONT: 2. GenieACS Menjalankan Provision & Menyuntik Kredensial
    ACS->>ONT: SetParameterValues (ConnectionRequestUsername, ConnectionRequestPassword)
    ONT-->>ACS: SetParameterValuesResponse (Status: 0 / Sukses)
    Note over ACS: 3. GenieACS Otomatis Update Database Internal
    Note over ACS,ONT: 4. Kredensial Sinkron - Summon Siap Digunakan
    ACS->>ONT: HTTP GET ConnectionRequestURL (Digest Auth: admin:acsadmin12345)
    ONT-->>ACS: 200 OK (Summon Berhasil)
```

---

## 3. Langkah Konfigurasi GenieACS

> Konfigurasi ini **sudah termasuk** di folder `db/` sebagai provision `inform` dan preset `inform` (weight `-10`, tanpa precondition, jalan di setiap sesi). Setelah `install.sh`, tidak perlu membuat manual. Langkah di bawah hanya untuk server custom.
>
> Config `cwmp.connectionRequestAuth` menerima: `AUTH(username param,"acsadmin12345") || AUTH("admin","acsadmin12345") || AUTH("acs","acsadmin12345")` atau username/password yang tersimpan di device.

### A. Daftarkan Script Provision (`inform`)
Buat provision baru di menu **Admin > Provisions** (atau via NBI API `PUT /provisions/inform`):

```javascript
// Target parameter TR-069 ManagementServer
const mgmt = "InternetGatewayDevice.ManagementServer.";

// 1. ACS Username/Password + Connection Request credentials
declare(mgmt + "Username", {value: 1}, {value: "admin"});
declare(mgmt + "Password", {value: 1}, {value: "acsadmin12345"});
declare(mgmt + "ConnectionRequestUsername", {value: 1}, {value: "admin"});
declare(mgmt + "ConnectionRequestPassword", {value: 1}, {value: "acsadmin12345"});

// 2. Aktifkan Periodic Inform agar ONT rutin menyapa ACS
declare(mgmt + "PeriodicInformEnable", {value: 1}, {value: true});
declare(mgmt + "PeriodicInformInterval", {value: 1}, {value: 200}); // Tiap 200 detik

// 3. ZTE: matikan random inform (attr null: tidak di-fetch, hanya ditulis bila parameter ada, aman untuk non-ZTE)
declare("InternetGatewayDevice.ManagementServer.X_CU_RandomInformEnable", null, {value: false});
```

> **Catatan Sintaks:**
> - `{value: 1}` pada argumen kedua memastikan GenieACS mengirim perintah commit/tulis ke ONT (*CPE write*).
> - Nilai `admin` / `acsadmin12345` adalah kredensial standar untuk ACS dan Connection Request.

### B. Hubungkan ke Preset (Triggers)
Di menu **Admin > Presets**, buat rule baru:
- **Name:** `inform`
- **Events:** kosong (jalan di setiap sesi)
- **Precondition:** kosong
- **Weight:** `-10`
- **Provisions:** `inform`

---

## 4. Automasi via REST API / NBI (Node.js Script)

Jika ingin mengaplikasikan langsung via terminal / server backend:

```javascript
const http = require('http');

const provisionScript = `
const mgmt = "InternetGatewayDevice.ManagementServer.";
declare(mgmt + "Username", {value: 1}, {value: "admin"});
declare(mgmt + "Password", {value: 1}, {value: "acsadmin12345"});
declare(mgmt + "ConnectionRequestUsername", {value: 1}, {value: "admin"});
declare(mgmt + "ConnectionRequestPassword", {value: 1}, {value: "acsadmin12345"});
declare(mgmt + "PeriodicInformEnable", {value: 1}, {value: true});
declare(mgmt + "PeriodicInformInterval", {value: 1}, {value: 200});
declare(mgmt + "X_CU_RandomInformEnable", null, {value: false});
`;

const req = http.request({
  hostname: '127.0.0.1', // NBI hanya listen di localhost: jalankan script ini di server GenieACS
  port: 7557,
  path: '/provisions/inform',
  method: 'PUT',
  headers: { 'Content-Type': 'text/plain' }
}, (res) => {
  console.log(`Update provision status: ${res.statusCode}`);
});

req.write(provisionScript);
req.end();
```

---

## 5. Tips Percepat Sinkronisasi Kredensial
1. **Reboot ONT:** Bila tidak ingin menunggu timer *Periodic Inform* (misal interval 5-10 menit), cukup matikan-nyalakan modem pelanggan atau kirim perintah reboot dari OLT. Begitu ONT menyala, ia langsung mengirim event `1 BOOT` dan seketika disuntik kredensial baru.
2. **Kredensial Default Pabrikan:** Jika modem baru dipasang dan belum terinjeksi, kredensial default yang sering digunakan vendor ONT antara lain:
   - `admin` : `admin`
   - `zte` : `zte`
   - `user` : `user`
   - `superadmin` : `superadmin`
