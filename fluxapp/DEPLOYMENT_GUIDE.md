# Firebase Hosting Deployment Rehberi

## 📋 Gereksinimler
- Node.js yüklü olmalı
- Firebase CLI yüklü olmalı
- Firebase projesine erişim

## 🚀 ADIM ADIM DEPLOYMENT

### 1. Firebase CLI Kurulumu (Eğer yoksa)

```powershell
npm install -g firebase-tools
```

### 2. Firebase'e Giriş Yap

```powershell
firebase login
```

Tarayıcı açılacak, Google hesabınızla giriş yapın.

### 3. Firebase Projesini Seç

```powershell
cd c:\Users\user\Desktop\flux1702.app\flux.app
firebase use --add
```

Listedensupabase projenizi seçin (ybzgbirvpaeagktcxica).

### 4. Deploy Et!

```powershell
firebase deploy --only hosting
```

### 5. URL'leri Al

Deploy tamamlandıktan sonra şu URL'leri alacaksın:

```
Gizlilik Politikası:
https://YOUR_PROJECT_ID.web.app/privacy-policy.html

Kullanım Koşulları:
https://YOUR_PROJECT_ID.web.app/terms-of-service.html
```

## ✅ Başarılı Deploy Kontrolü

1. Tarayıcıda URL'i aç
2. Sayfa düzgün görünüyor mu?
3. Responsive mi? (mobilde test et)

## 🔗 Store'larda Kullan

**Google Play Console:**
- Privacy Policy URL: `https://YOUR_PROJECT_ID.web.app/privacy-policy.html`

**Apple App Store Connect:**
- Privacy Policy URL: `https://YOUR_PROJECT_ID.web.app/privacy-policy.html`

## 🔄 Güncelleme

Sayfaları güncelledikten sonra:

```powershell
firebase deploy --only hosting
```

Otomatik güncellenir!

## ❓ Sorun Giderme

**"Firebase command not found":**
```powershell
npm install -g firebase-tools
```

**"No project selected":**
```powershell
firebase use --add
```

**Deploy başarısız:**
- firebase.json dosyasını kontrol et
- web_legal klasörünün olduğundan emin ol
