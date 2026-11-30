select order_id, ordered_at, customer_id, status, total_amount
from {{ source('raw', 'orders') }}
where status = 'paid'