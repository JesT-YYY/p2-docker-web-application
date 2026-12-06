# ขั้นที่ 1: โรงงาน ติดตั้ง library ไว้ที่ /install
FROM python:3.13-slim AS build
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

# ขั้นที่ 2: กล่องที่ส่งลูกค้า ไม่มี pip
FROM python:3.13-slim
RUN pip uninstall -y pip
COPY --from=build /install /usr/local
WORKDIR /app
COPY app.py .
USER 10001:10001
EXPOSE 5000
CMD ["python", "app.py"]
