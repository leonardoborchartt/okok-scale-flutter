# OKOK Scale App (Flutter — iOS)

App Flutter minimalista para coletar o peso de balanças corporais **OKOK** via Bluetooth Low Energy (BLE) e registrar o histórico localmente.

## Funcionalidades atuais (v1)
- **Aba Peso**: exibe a leitura atual capturada via BLE, botão para buscar a balança, botão **Registrar Peso** (BLE) e botão **Manual**, além do histórico salvo localmente.
- **Aba Scanner BLE**: lista dispositivos próximos com dados brutos (`Manufacturer Data` e `Service Data` em hexadecimal), botão **Copiar Hex** e opção **Conectar GATT** para inspecionar o protocolo exato da sua balança.

---

## Como gerar o `.ipa` na nuvem (Windows → iPhone 13 Pro)

O projeto já inclui o workflow [ios-build.yml](.github/workflows/ios-build.yml) que compila o app no `macos-latest` do **GitHub Actions** sem precisar de Mac ou conta Apple Developer paga.

### 1. Suba o projeto para um repositório no GitHub
```powershell
git init
git add .
git commit -m "Initial OKOK Scale Flutter app"
git branch -M main
git remote add origin https://github.com/SEU_USUARIO/okok-scale-flutter.git
git push -u origin main
```

### 2. Baixe o `.ipa` compilado
1. No GitHub, abra a aba **Actions** do seu repositório.
2. Aguarde o workflow **Build iOS (Unsigned IPA)** finalizar (leva ~4–6 minutos).
3. No final da página da execução, em **Artifacts**, baixe **`okok-scale-ios-unsigned`** e extraia o arquivo `okok-scale-ios-unsigned.ipa`.

### 3. Instale no iPhone 13 Pro (via Sideloadly no Windows)
1. Baixe e instale o **Sideloadly** no Windows (e o iTunes/Apple Devices caso o PC ainda não reconheça o iPhone).
2. Conecte o **iPhone 13 Pro** ao PC via cabo USB e toque em **Confiar** no iPhone.
3. Abra o Sideloadly, arraste o `okok-scale-ios-unsigned.ipa`, informe seu **Apple ID** normal e clique em **Start**.
4. No iPhone, vá em **Ajustes → Geral → Gestão de VPN e Dispositivos**, toque no seu Apple ID e em **Confiar**.
5. Abra o app **OKOK Scale** e permita o acesso ao Bluetooth!

---

## Como descobrir o protocolo exato da sua balança OKOK
1. Abra a aba **Scanner BLE** e toque em **Buscar**.
2. Suba na balança para ela ligar e começar a transmitir.
3. Veja o dispositivo que aparece com o sinal mais forte (ou nome como `OKOK`, `Chipsea`, etc.).
4. Se o peso já aparecer decodificado automaticamente, basta voltar na aba **Peso** e tocar em **Registrar Peso**.
5. Caso o peso ainda não seja reconhecido automaticamente, toque em **Copiar Hex** enquanto estiver em cima da balança e envie os bytes aqui para ajustarmos o `ScaleParser` exatamente para o seu modelo!
