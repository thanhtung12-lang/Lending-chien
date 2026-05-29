package com.group2.lending.disbursement.common;

import org.springframework.http.HttpStatus;
import org.springframework.web.server.ResponseStatusException;

import java.math.BigDecimal;
import java.util.Map;
import java.util.Set;

public final class ValidationSupport {
    private ValidationSupport() {}

    public static Map<String,Object> body(Map<String,Object> body) {
        if (body == null || body.isEmpty()) bad("Request body must not be empty");
        return body;
    }

    public static Object require(Map<String,Object> body, String field) {
        body(body);
        Object value = body.get(field);
        if (value == null || (value instanceof String s && s.isBlank())) bad("Missing required field: " + field);
        return value;
    }

    public static String requireString(Map<String,Object> body, String field) {
        return String.valueOf(require(body, field));
    }

    public static BigDecimal requirePositiveDecimal(Map<String,Object> body, String field) {
        BigDecimal value = decimal(require(body, field), field);
        if (value.compareTo(BigDecimal.ZERO) <= 0) bad(field + " must be > 0");
        return value;
    }

    public static int requirePositiveInt(Map<String,Object> body, String field) {
        int value;
        try { value = Integer.parseInt(String.valueOf(require(body, field))); }
        catch (Exception ex) { throw new ResponseStatusException(HttpStatus.BAD_REQUEST, field + " must be a valid integer"); }
        if (value <= 0) bad(field + " must be > 0");
        return value;
    }

    public static BigDecimal decimal(Object raw, String field) {
        try { return new BigDecimal(String.valueOf(raw)); }
        catch (Exception ex) { throw new ResponseStatusException(HttpStatus.BAD_REQUEST, field + " must be a valid number"); }
    }

    public static void requireEnum(String field, Object raw, String... values) {
        String value = String.valueOf(raw);
        if (!Set.of(values).contains(value)) bad(field + " must be one of " + Set.of(values));
    }

    public static void requireCurrentStatus(Object current, String entity, String... allowed) {
        String status = String.valueOf(current);
        if (!Set.of(allowed).contains(status)) conflict(entity + " status " + status + " is not allowed. Expected one of " + Set.of(allowed));
    }

    public static void bad(String message) { throw new ResponseStatusException(HttpStatus.BAD_REQUEST, message); }
    public static void conflict(String message) { throw new ResponseStatusException(HttpStatus.CONFLICT, message); }
}
