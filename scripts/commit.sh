#!/bin/bash
echo "Добавление изменений..."
git add .
echo "Введите сообщение коммита:"
read message
git commit -m "$message"
echo "Пуш в origin..."
git push origin main
echo "Готово!"
