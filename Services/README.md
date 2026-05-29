# Lending Microservices Demo

Small Gradle Spring Boot demo for the lending workflow in `../ImagesFlow/basicFlow.png`.

## Services

| Service | Port | Schema | Main endpoints |
|---|---:|---|---|
| customer-service | 8081 | customer_svc | `/api/v1/customers` |
| product-service | 8082 | product_svc | `/api/v1/loan-products`, `/api/v1/loan-products/{id}/quote` |
| los-service | 8083 | los_svc | `/api/v1/loan-applications`, `/api/v1/loan-applications/{id}/submit` |
| document-service | 8084 | document_svc | `/api/v1/documents`, `/api/v1/documents/{id}/files`, `/api/v1/documents/{id}/verify` |
| scoring-service | 8085 | scoring_svc | `/api/v1/credit-scores/requests`, `/api/v1/credit-scores/requests/{id}/result` |
| risk-service | 8086 | risk_svc | `/api/v1/risk-assessments`, `/api/v1/risk-assessments/{id}/evaluate` |
| approval-service | 8087 | approval_svc | `/api/v1/approval-requests`, `/api/v1/approval-requests/{id}/actions` |
| contract-service | 8088 | contract_svc | `/api/v1/contracts`, `/api/v1/contracts/{id}/signatures` |
| disbursement-service | 8089 | disbursement_svc | `/api/v1/disbursements`, `/api/v1/disbursements/{id}/execute` |
| lms-service | 8090 | lms_svc | `/api/v1/loan-accounts`, `/api/v1/loan-accounts/{id}/schedules` |
| repayment-service | 8091 | repayment_svc | `/api/v1/repayments`, `/api/v1/repayments/{id}/execute` |

## Database

Create the database and schemas:

```bash
createdb lending_platform
PGPASSWORD=123456 psql -h localhost -U postgres -d lending_platform -f ../MigrationSql/lending_microservices_postgres.sql
```

Each service uses one schema in the shared `lending_platform` database to simulate database-per-service for a course demo.

## Build

```bash
cd Services
gradle clean build
```

## Run locally

Run each service in a separate terminal:

```bash
cd /home/hcm/Downloads/Group2_MCS/Projects/Services/customer-service
../../Tools/gradle-9.5.1/bin/gradle bootRun
cd /home/hcm/Downloads/Group2_MCS/Projects/Services/product-service
../../Tools/gradle-9.5.1/bin/gradle bootRun
cd /home/hcm/Downloads/Group2_MCS/Projects/Services/los-service
../../Tools/gradle-9.5.1/bin/gradle bootRun
cd /home/hcm/Downloads/Group2_MCS/Projects/Services/document-service
../../Tools/gradle-9.5.1/bin/gradle bootRun
cd /home/hcm/Downloads/Group2_MCS/Projects/Services/scoring-service
../../Tools/gradle-9.5.1/bin/gradle bootRun
cd /home/hcm/Downloads/Group2_MCS/Projects/Services/risk-service
../../Tools/gradle-9.5.1/bin/gradle bootRun
cd /home/hcm/Downloads/Group2_MCS/Projects/Services/approval-service
../../Tools/gradle-9.5.1/bin/gradle bootRun
cd /home/hcm/Downloads/Group2_MCS/Projects/Services/contract-service
../../Tools/gradle-9.5.1/bin/gradle bootRun
cd /home/hcm/Downloads/Group2_MCS/Projects/Services/disbursement-service
../../Tools/gradle-9.5.1/bin/gradle bootRun
cd /home/hcm/Downloads/Group2_MCS/Projects/Services/lms-service
../../Tools/gradle-9.5.1/bin/gradle bootRun
cd /home/hcm/Downloads/Group2_MCS/Projects/Services/repayment-service
../../Tools/gradle-9.5.1/bin/gradle bootRun
```

Health checks are available at `/actuator/health` on every service port.

## Docker

```bash
cd Services
docker compose up --build
```

The compose file starts PostgreSQL, initializes `lending_platform` from the SQL migration, and starts all services.

## Postman

Import `Services/Lending_Microservices_Demo.postman_collection.json`.
Run requests in numeric order. Step 03 automatically stores the first product id into collection variable `productId`; later requests store their ids automatically as well.


## Convenience scripts

```bash
cd Services
./scripts/start-local.sh
./scripts/smoke-test.sh
./scripts/stop-local.sh
```

`smoke-test.sh` drives the same simplified manual workflow as the Postman collection by calling every critical endpoint in order.

## Terminal UI quản lý services

Chạy UI terminal:

```bash
cd /home/hcm/Downloads/Group2_MCS/Projects/Services
./lending-ui.sh
```

Menu hỗ trợ start/kill all services, start/kill từng service, xem log, build jar từng service, build Docker image, build image trực tiếp vào Minikube, deploy Kubernetes local, xem Kubernetes logs/describe/status/port-forward và xem đường dẫn Postman collection.

Menu cũng có option `18. Services running` để chỉ hiển thị các service đang chạy kèm PID, port và health.

Menu có option `998. Check required system missing + auto patch` để dò môi trường máy học viên. Ưu tiên đầu tiên là kiểm tra thư mục [`../Tools/gradle-9.5.1`](../Tools/gradle-9.5.1); nếu thiếu nhưng có file zip [`../Tools/gradle-9.5.1-all.zip`](../Tools/gradle-9.5.1-all.zip) thì script sẽ hỏi để giải nén, nếu thiếu cả zip thì hỏi để tải Gradle về rồi giải nén đúng cấu trúc này. Sau đó chức năng kiểm tra `java`, `javac`, `curl`, `unzip`, `psql`, Docker, `kubectl`, Minikube, quyền Docker, kết nối PostgreSQL và các file project bắt buộc. Nếu thiếu dependency hệ thống trên Linux, script sẽ hỏi trước khi chạy cài đặt hoặc patch tương ứng.

Với Minikube local, nên dùng option `19. Build all service to Minikube image` hoặc `20. Build one service to Minikube image` trước khi deploy bằng option `8` hoặc `9`, vì image được build trực tiếp vào Docker daemon của Minikube.

Các option Kubernetes/Minikube quan trọng:

- `8`: deploy tất cả service đã có image lên Kubernetes local.
- `9`: deploy một service đã có image lên Kubernetes local.
- `19`: build image tất cả service trực tiếp vào Minikube.
- `20`: build image một service trực tiếp vào Minikube.
- `21`: xóa một service khỏi Kubernetes local.
- `26`: build image và deploy tất cả service lên Minikube.
- `27`: build image và deploy một service lên Minikube.
- `28`: shutdown toàn bộ service khỏi Kubernetes local.
- `29`: shutdown một service khỏi Kubernetes local.
- `30`: mở Minikube dashboard.

Kubernetes manifest được sinh vào [`k8s/`](k8s/). Mặc định service trong Kubernetes kết nối PostgreSQL ở host `host.minikube.internal`; có thể đổi bằng biến môi trường `K8S_DB_HOST`.

Chạy unit test cho UI script:

```bash
cd /home/hcm/Downloads/Group2_MCS/Projects
Services/scripts/test-lending-ui.sh
```

Các biến môi trường có thể override:

```bash
JAVA_BIN=/usr/lib/jvm/java-17-openjdk-amd64/bin/java \
IMAGE_PREFIX=lending \
IMAGE_TAG=local \
K8S_NAMESPACE=lending-demo \
K8S_DB_HOST=host.minikube.internal \
./lending-ui.sh
```

## Build từng service trong đúng thư mục service

Mỗi service bây giờ là một Gradle project độc lập, có [`settings.gradle`](customer-service/settings.gradle) và [`build.gradle`](customer-service/build.gradle) riêng. Vì vậy có thể sửa service nào thì vào đúng thư mục service đó build service đó, không cần build các service khác.

Ví dụ build customer-service:

```bash
cd /home/hcm/Downloads/Group2_MCS/Projects/Services/customer-service
../../Tools/gradle-9.5.1/bin/gradle clean build --no-daemon
```

Build product-service:

```bash
cd /home/hcm/Downloads/Group2_MCS/Projects/Services/product-service
../../Tools/gradle-9.5.1/bin/gradle clean build --no-daemon
```

Chạy riêng một service:

```bash
cd /home/hcm/Downloads/Group2_MCS/Projects/Services/customer-service
../../Tools/gradle-9.5.1/bin/gradle bootRun
```

File jar của từng service nằm trong thư mục riêng:

```bash
Services/customer-service/build/libs/customer-service-0.0.1-SNAPSHOT.jar
Services/product-service/build/libs/product-service-0.0.1-SNAPSHOT.jar
```

Lưu ý: cần cài JDK có `javac`, khuyến nghị OpenJDK 17 JDK:

```bash
sudo apt update
sudo apt install -y openjdk-17-jdk
export JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
export PATH=$JAVA_HOME/bin:/home/hcm/Downloads/Group2_MCS/Projects/Tools/gradle-9.5.1/bin:$PATH
```
