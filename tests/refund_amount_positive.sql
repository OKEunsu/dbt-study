select * from {{ ref('fct_refunds_approved') }}
where refund_amount <= 0