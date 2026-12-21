# ContablePro (iOS `.ipa`)

Native SwiftUI (iOS 17+, Swift 5.9) accounting, commission pass-through, and sales app pre-seeded with your initial ledger (`Brawl Stars` + `8BP IOS`).

## Modules Included

1. **Inicio (Dashboard)** — Total own inflows, net cash held across accounts, receivables (`Por Cobrar`), pending pass-through payouts (`Por Enviar %`), quick actions (`+ Abono`, `+ Comisión %`, `+ Venta`), payment method strip, and recent activity.
2. **Proyectos y Deudas** — Multi-project client debt tracker with partial payments, progress bars, custom payment method icons, and 1-tap WhatsApp/Telegram balance copy (`Copiar Resumen`).
3. **Comisiones %** — Track payments received for pass-through clients where you keep a `%` fee and forward the remainder, with live calculator preview and `Pendiente` / `Enviado` status tracking.
4. **Sistema de Ventas & Catálogo** — Full product catalog (digital or stocked, price + cost for automatic profit calculation) and multi-item sales builder supporting full payment, partial abonos, or pending/fiado sales.
5. **Cuentas, Clientes y Respaldo JSON** — Live totals per payment method (`Binance`, `Nequi`, `USDT`, `PayPal`, `Bancolombia`, `Daviplata`, `Zelle`, `Efectivo`, `Transferencia`), client directory, and JSON backup export/import.

## How to Build the `.ipa`

### Option A: From Windows (Free via GitHub Actions — Recommended)
1. Push this folder to a GitHub repository (private or public):
   ```powershell
   git init
   git add .
   git commit -m "Initial ContablePro iOS app"
   git branch -M main
   git remote add origin https://github.com/<your-user>/<your-repo>.git
   git push -u origin main
   ```
2. Open the **Actions** tab on GitHub, click **Build ContablePro IPA**, and download the **`ContablePro-iOS-IPA`** artifact (`ContablePro.ipa`).
3. Install `ContablePro.ipa` on your iPhone using **TrollStore**, **AltStore**, **SideStore**, **ESign**, or **Sideloadly**.

### Option B: On macOS with Xcode
```bash
chmod +x scripts/build_ipa.sh
./scripts/build_ipa.sh
```
This outputs `ContablePro.ipa` in the project root.
