-- ============================================
-- CREATE COMMENT
-- ============================================

CREATE OR REPLACE PROCEDURE public.create_comment(
    p_member_id INTEGER,
    p_review_id INTEGER,
    p_comment_text TEXT,
    p_parent_comment_id INTEGER DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
BEGIN
    -- Check if member exists
    IF NOT EXISTS (
        SELECT 1
        FROM public.member
        WHERE id = p_member_id
    ) THEN
        RAISE EXCEPTION 'Member does not exist.';
    END IF;

    -- Check if review exists
    IF NOT EXISTS (
        SELECT 1
        FROM public.review
        WHERE id = p_review_id
    ) THEN
        RAISE EXCEPTION 'Review does not exist.';
    END IF;

    -- Validate comment text
    IF p_comment_text IS NULL
        OR p_comment_text !~ '[^[:space:]]' THEN
        RAISE EXCEPTION 'Comment text cannot be empty.';
    END IF;

    -- Validate parent comment if replying
    IF p_parent_comment_id IS NOT NULL THEN

        IF NOT EXISTS (
            SELECT 1
            FROM public.comment
            WHERE id = p_parent_comment_id
              AND review_id = p_review_id
              AND deleted_at IS NULL
        ) THEN
            RAISE EXCEPTION 'Invalid parent comment.';
        END IF;

    END IF;

    -- Prevent review authors from commenting on their own reviews
    IF p_parent_comment_id IS NULL AND EXISTS (
        SELECT 1
        FROM public.review
        WHERE id = p_review_id
        AND member_id = p_member_id
    ) THEN
        RAISE EXCEPTION
            'You cannot create a top-level comment on your own review.';
    END IF;

    -- Review authors may only reply to other members
    IF p_parent_comment_id IS NOT NULL
        AND EXISTS (
            SELECT 1
            FROM public.review
            WHERE id = p_review_id
            AND member_id = p_member_id
        )
        AND EXISTS (
            SELECT 1
            FROM public.comment
            WHERE id = p_parent_comment_id
            AND member_id = p_member_id
        )
    THEN
        RAISE EXCEPTION
            'You can only reply to comments made by other members on your review.';
    END IF;

    -- Insert comment
    INSERT INTO public.comment (
        member_id,
        review_id,
        comment_text,
        parent_comment_id
    )
    VALUES (
        p_member_id,
        p_review_id,
        TRIM(p_comment_text),
        p_parent_comment_id
    );
END;
$$;

-- ============================================
-- GET COMMENTS
-- ============================================

CREATE OR REPLACE FUNCTION public.get_comments(
    p_review_id INTEGER
)
RETURNS TABLE (
    comment_id INTEGER,
    review_id INTEGER,
    member_id INTEGER,
    username VARCHAR(50),
    parent_comment_id INTEGER,
    comment_text TEXT,
    created_at TIMESTAMP,
    deleted_at TIMESTAMP
)
LANGUAGE plpgsql
AS $$
BEGIN
    -- Check if review exists
    IF NOT EXISTS (
        SELECT 1
        FROM public.review r
        WHERE r.id = p_review_id
    ) THEN
        RAISE EXCEPTION 'Review does not exist.';
    END IF;

    -- Retrieve comments and replies
    RETURN QUERY
    SELECT
        c.id,
        c.review_id,
        c.member_id,
        m.username,
        c.parent_comment_id,
        CASE
            WHEN c.deleted_at IS NOT NULL
                THEN '[Deleted comment]'
            ELSE c.comment_text
        END,
        c.created_at,
        c.deleted_at
    FROM public.comment c
    JOIN public.member m
        ON c.member_id = m.id
    WHERE c.review_id = p_review_id
    ORDER BY c.created_at ASC, c.id ASC;
END;
$$;

-- ============================================
-- DELETE COMMENT
-- ============================================

CREATE OR REPLACE PROCEDURE public.delete_comment(
    p_member_id INTEGER,
    p_comment_id INTEGER
)
LANGUAGE plpgsql
AS $$
BEGIN
    -- Check if member exists
    IF NOT EXISTS (
        SELECT 1
        FROM public.member
        WHERE id = p_member_id
    ) THEN
        RAISE EXCEPTION 'Member does not exist.';
    END IF;

    -- Check if comment exists
    IF NOT EXISTS (
        SELECT 1
        FROM public.comment
        WHERE id = p_comment_id
    ) THEN
        RAISE EXCEPTION 'Comment does not exist.';
    END IF;

    -- Check if member owns the comment
    IF NOT EXISTS (
        SELECT 1
        FROM public.comment
        WHERE id = p_comment_id
          AND member_id = p_member_id
    ) THEN
        RAISE EXCEPTION 'You can only delete your own comments.';
    END IF;

    -- Check if comment is already deleted
    IF EXISTS (
        SELECT 1
        FROM public.comment
        WHERE id = p_comment_id
          AND deleted_at IS NOT NULL
    ) THEN
        RAISE EXCEPTION 'Comment has already been deleted.';
    END IF;

    -- Soft-delete comment
    UPDATE public.comment
    SET deleted_at = CURRENT_TIMESTAMP
    WHERE id = p_comment_id
      AND member_id = p_member_id
      AND deleted_at IS NULL;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Comment could not be deleted.';
    END IF;
END;
$$;