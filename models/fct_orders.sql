select order_id, ordered_at, customer_id, total_amount
from {{ ref('stg_orders') }}