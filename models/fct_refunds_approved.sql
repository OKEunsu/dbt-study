select r.refund_id, r.order_id, r.refund_amount
from {{ source('raw', 'refunds') }} r
join {{ ref('stg_orders') }} o on r.order_id = o.order_id
where r.refund_status = 'approved'