@echo off
echo 📦 Création du fichier lib_secure_mail_ready.zip ...
cd /d "%~dp0"
if exist lib_secure_mail_ready.zip del lib_secure_mail_ready.zip
powershell -command "Compress-Archive -Path lib -DestinationPath lib_secure_mail_ready.zip"
echo ✅ Fichier généré : lib_secure_mail_ready.zip
pause