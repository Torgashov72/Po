@echo off
echo Добавление изменений...
git add .
set /p message=Введите сообщение коммита:
git commit -m "%message%"
echo Пуш в origin...
git push origin main
echo Готово!
pause
