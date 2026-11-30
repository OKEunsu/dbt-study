# dbt 직접 만들어 보기 (ShopLab 데이터)

> 상태: 7단계 모두 끝냈다(2026-11-30). `./dbt build` 결과 7개 모두 통과, 순매출 8,800,000.
> 정리하면서 고친 것: `refund_amount_positive.sql`이 `models/`에 있어 테스트가 아니라 표로 만들어졌다. `tests/`로 옮겨 테스트로 돈다.
>
> 데이터 파일 `practice.duckdb`는 git에 넣지 않았다(특강 실습 자료에서 복사한 것). 다시 돌리려면 `~/Desktop/shoplab-handout/shoplab.duckdb`를 `practice.duckdb`로 복사하고, 설치는 `uv venv --python 3.12 .venv && uv pip install --python .venv/bin/python -r requirements.txt`로 한다.

ShopLab은 완성된 파일만 있어서 무엇을 볼지 알기 어렵다. 여기서는 빈 폴더에서 같은 결과를 한 단계씩 직접 만든다.
목표는 하나다. **10월 순매출 8,800,000원이 나오게 만든다.**

- 데이터: `practice.duckdb`에 원본 표 4개만 들어 있다(`raw.orders`, `raw.order_items`, `raw.refunds`, `raw.sessions`). ShopLab에서 복사했다.
- dbt는 이미 설치돼 있다(`.venv`). 명령은 이 폴더에서 `./dbt <명령>`으로 부른다.
- 아래 파일 내용은 복사하지 말고 직접 쳐 본다. 치면서 "이 줄은 왜 있지?"를 생각하는 게 공부다.
- 단계마다 "나와야 하는 결과"는 같은 순서로 미리 돌려 확인한 값이다(2026-11-30).
- 시작할 때 `dbt v2 is available` 안내가 나오면 무시한다. 지금은 v1로 배운다.

```
[원본 raw.*]
   |  source()
   v
[stg_orders]  상태 정리(paid만)
   |  ref()
   v
[fct_orders] [fct_refunds_approved]
   |
   v
[순매출 = 주문액 - 승인 환불액]
```

터미널에서 먼저 이 폴더로 간다.

```bash
cd ~/dev/projects/dbt-study
```

---

## 1단계. 프로젝트 만들기 (10분)

알게 되는 것: dbt 프로젝트는 파일 두 개로 시작한다. 프로젝트 설명과 DB 연결 정보다.

`dbt_project.yml`을 만든다.

```yaml
name: practice
version: '1.0.0'
config-version: 2
profile: practice
model-paths: [models]
test-paths: [tests]
```

`profiles.yml`을 만든다. 어느 DB에 붙을지 적는 파일이다.

```yaml
practice:
  target: local
  outputs:
    local:
      type: duckdb
      path: practice.duckdb
      schema: main
      threads: 1
```

폴더 두 개를 만들고 연결을 확인한다.

```bash
mkdir -p models tests
./dbt debug
```

나와야 하는 결과: 마지막 줄에 `All checks passed!`

생각해 볼 것: `dbt_project.yml`의 `profile: practice`와 `profiles.yml` 첫 줄 `practice:`는 왜 같아야 할까?

---

## 2단계. 원본 표 알려 주기: source (10분)

알게 되는 것: dbt는 원본 표를 마음대로 찾지 않는다. "여기 원본이 있다"고 먼저 적어 준다.

`models/sources.yml`을 만든다.

```yaml
version: 2
sources:
  - name: raw
    schema: raw
    tables:
      - name: orders
      - name: order_items
      - name: refunds
      - name: sessions
```

```bash
./dbt ls --resource-type source
```

나와야 하는 결과: `source:practice.raw.orders` 등 4줄

---

## 3단계. 첫 모델: SELECT 하나가 표 하나 (15분)

알게 되는 것: 모델은 `.sql` 파일 하나다. 안에는 SELECT 하나만 쓴다. dbt가 그 결과를 DB에 만든다.

`models/stg_orders.sql`을 만든다. **일부러 상태 필터 없이** 쓴다.

```sql
select order_id, ordered_at, customer_id, status, total_amount
from {{ source('raw', 'orders') }}
```

```bash
./dbt run
./dbt show --inline "select status, count(*) as n, sum(total_amount) as amt from {{ ref('stg_orders') }} group by 1"
```

나와야 하는 결과:

- `dbt run`: `OK created sql view model main.stg_orders`
- `dbt show`: paid 100건 10,000,000 / cancelled 10건 1,000,000 / test 10건 1,000,000

생각해 볼 것:

- 결과에 `view`라고 나온다. 표(table)가 아니라 뷰로 만들어졌다. 7단계에서 바꾼다.
- 이대로 매출을 더하면 12,000,000이 된다. 취소와 테스트 주문이 섞였다.

---

## 4단계. 테스트로 잘못을 잡기 (20분)

알게 되는 것: 테스트는 "이 약속을 어긴 행을 찾는 SELECT"다. 찾은 행이 0개면 통과다.

`models/schema.yml`을 만든다.

```yaml
version: 2
models:
  - name: stg_orders
    columns:
      - name: order_id
        data_tests:
          - unique
          - not_null
      - name: status
        data_tests:
          - accepted_values:
              arguments:
                values: [paid]
```

```bash
./dbt test
```

나와야 하는 결과: 3개 중 1개 실패. `FAIL 2 accepted_values_stg_orders_status__paid`, `Got 2 results`
→ 약속에 없는 상태값이 2종류(cancelled, test) 있다는 뜻이다.

이제 모델을 고친다. `models/stg_orders.sql` 끝에 한 줄을 더한다.

```sql
where status = 'paid'
```

```bash
./dbt build
```

나와야 하는 결과: 모델 1개 OK, 테스트 3개 PASS. `ERROR=0`

생각해 볼 것: `dbt build`는 `run`(모델 만들기)과 `test`(검사)를 순서대로 한 번에 한다.

---

## 5단계. 모델끼리 잇기: ref (25분)

알게 되는 것: 다른 모델을 쓸 때는 표 이름 대신 `ref('모델이름')`을 쓴다. dbt는 이것으로 만드는 순서를 정하고 계보(누가 누구를 쓰는지)를 안다.

`models/fct_orders.sql`을 만든다.

```sql
select order_id, ordered_at, customer_id, total_amount
from {{ ref('stg_orders') }}
```

`models/fct_refunds_approved.sql`을 만든다. **일부러 함정이 있는 버전**이다.

```sql
select r.refund_id, r.order_id, r.refund_amount
from {{ source('raw', 'refunds') }} r
where r.refund_status = 'approved'
```

```bash
./dbt build
./dbt show --inline "select (select sum(total_amount) from {{ ref('fct_orders') }}) - (select sum(refund_amount) from {{ ref('fct_refunds_approved') }}) as net_revenue"
```

나와야 하는 결과: `8785000`. 정답 8,800,000보다 15,000원 적다.

생각해 볼 것: 15,000원은 어디서 왔을까? 힌트: 취소된 주문에도 승인 환불이 붙어 있다. 취소 주문은 처음부터 매출에 없으니 그 환불도 빼면 안 된다.

고친다. `fct_refunds_approved.sql`의 `from` 줄 아래에 한 줄을 넣는다.

```sql
join {{ ref('stg_orders') }} o on r.order_id = o.order_id
```

```bash
./dbt build
./dbt show --inline "select (select sum(total_amount) from {{ ref('fct_orders') }}) - (select sum(refund_amount) from {{ ref('fct_refunds_approved') }}) as net_revenue"
```

나와야 하는 결과: `8800000` ← 목표 달성

계보도 본다.

```bash
./dbt ls --select +fct_refunds_approved
./dbt compile --select fct_refunds_approved
```

- `ls --select +모델`: 그 모델이 기대는 것을 모두 보여 준다(stg_orders, raw.orders, raw.refunds).
- `compile`: `ref()`와 `source()`가 실제 표 이름으로 바뀐 SQL을 보여 준다.

---

## 6단계. 내가 만든 테스트 (15분)

알게 되는 것: `unique` 같은 기본 테스트로 안 되는 약속은 SELECT를 직접 써서 테스트로 만든다(singular test).

`tests/refund_amount_positive.sql`을 만든다. "환불액은 0보다 커야 한다"는 약속이다.

```sql
select * from {{ ref('fct_refunds_approved') }}
where refund_amount <= 0
```

```bash
./dbt build
```

나와야 하는 결과: `PASS refund_amount_positive`. 전체 7개, `ERROR=0`

---

## 7단계. 뷰 대신 표로 만들기 (5분)

알게 되는 것: 모델을 뷰로 둘지 표로 둘지(materialization)를 프로젝트 설정에서 정한다.

`dbt_project.yml` 끝에 붙인다.

```yaml
models:
  practice:
    +materialized: table
```

```bash
./dbt run
```

나와야 하는 결과: 3개 모두 `created sql table model`

---

## 다 끝나면

- 노트북 `~/Desktop/shoplab-handout/practice.ipynb` 5장(지표 정의, `metrics.yml`)을 읽는다. 이제는 무엇을 보는지 알 것이다.
- 가계부 데이터로 옮길 때 대응:
  - `raw.orders` → 원본 거래 표
  - `stg_orders`의 `where status = 'paid'` → 이체·카드대금·0원 행 정리
  - `accepted_values` → 등록된 분류 이름만 있는지
  - singular test → 이체 +/− 짝이 맞는지, 종류별 부호가 맞는지
  - 순매출 8,800,000 정답 → 손으로 계산한 월별 합계

처음부터 다시 하려면: `models/`, `tests/`, `target/`, `logs/`를 지우고 `practice.duckdb`의 `main` 묶음을 지운다.
