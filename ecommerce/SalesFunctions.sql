-- ============================================
-- GET SALE ORDER SUMMARY
-- ============================================

CREATE OR REPLACE FUNCTION public.get_sale_order_summary(
    p_start_date DATE DEFAULT NULL,
    p_end_date DATE DEFAULT NULL,
    p_product_type VARCHAR DEFAULT NULL,
    p_gender VARCHAR DEFAULT NULL,
    p_status VARCHAR DEFAULT NULL,
    p_sort_by VARCHAR DEFAULT 'order_date'
)
RETURNS TABLE (
    order_id INTEGER,
    order_date TIMESTAMP,
    customer_name VARCHAR,
    gender CHARACTER(1),
    product_name VARCHAR,
    category VARCHAR,
    quantity NUMERIC,
    unit_price NUMERIC,
    total_amount NUMERIC,
    status VARCHAR
)
LANGUAGE plpgsql
AS $$
BEGIN
    -- Validate date range
    IF p_start_date > p_end_date THEN
        RAISE EXCEPTION
            'Start date cannot be later than end date.';
    END IF;

    -- Validate gender
    IF p_gender IS NOT NULL
        AND p_gender NOT IN ('M', 'F') THEN
        RAISE EXCEPTION 'Invalid gender.';
    END IF;

    -- Validate status
    IF p_status IS NOT NULL
        AND p_status NOT IN (
            'COMPLETED', 'PACKING', 'CANCELLED'
        ) THEN
        RAISE EXCEPTION 'Invalid order status.';
    END IF;

    -- Validate sorting option
    IF p_sort_by IS NULL OR p_sort_by NOT IN (
        'order_date',
        'total_amount',
        'customer_name',
        'status'
    ) THEN
        RAISE EXCEPTION 'Invalid sorting option.';
    END IF;

    RETURN QUERY
    SELECT
        so.id,
        so.order_datetime,
        m.username,
        m.gender,
        p.name,
        p.product_type,
        SUM(soi.quantity),
        p.unit_price,
        SUM(soi.quantity * p.unit_price),
        so.status

    FROM public.sale_order so

    JOIN public.member m
        ON so.member_id = m.id

    JOIN public.sale_order_item soi
        ON so.id = soi.sale_order_id

    JOIN public.product p
        ON soi.product_id = p.id

    WHERE
        (p_start_date IS NULL
            OR so.order_datetime::DATE >= p_start_date)

        AND (p_end_date IS NULL
            OR so.order_datetime::DATE <= p_end_date)

        AND (p_product_type IS NULL
            OR p.product_type = p_product_type)

        AND (p_gender IS NULL
            OR m.gender = p_gender)

        AND (p_status IS NULL
            OR so.status = p_status)

    GROUP BY
        so.id,
        so.order_datetime,
        m.username,
        m.gender,
        p.id,
        p.name,
        p.product_type,
        p.unit_price,
        so.status

    ORDER BY
        CASE WHEN p_sort_by = 'order_date'
            THEN so.order_datetime END DESC,

        CASE WHEN p_sort_by = 'total_amount'
            THEN SUM(soi.quantity * p.unit_price)
        END DESC,

        CASE WHEN p_sort_by = 'customer_name'
            THEN m.username END ASC,

        CASE WHEN p_sort_by = 'status'
            THEN so.status END ASC,

        so.id DESC,
        p.id ASC;

END;
$$;