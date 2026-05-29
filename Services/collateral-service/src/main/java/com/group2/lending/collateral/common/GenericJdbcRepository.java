
package com.group2.lending.collateral.common;

import org.springframework.dao.EmptyResultDataAccessException;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;

import java.math.BigDecimal;
import java.sql.Date;
import java.sql.Timestamp;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.*;
import java.util.stream.Collectors;

@Repository
public class GenericJdbcRepository {
    private final JdbcTemplate jdbcTemplate;
    public GenericJdbcRepository(JdbcTemplate jdbcTemplate) { this.jdbcTemplate = jdbcTemplate; }
    public List<Map<String,Object>> findAll(String schema, String table) { return jdbcTemplate.queryForList("select * from " + schema + "." + table + " order by created_at desc nulls last"); }
    public Map<String,Object> findById(String schema, String table, UUID id) {
        try { return jdbcTemplate.queryForMap("select * from " + schema + "." + table + " where id=?", id); }
        catch (EmptyResultDataAccessException ex) { throw new ResponseStatusException(HttpStatus.NOT_FOUND, table + " not found: " + id); }
    }
    public Optional<Map<String,Object>> findOne(String sql, Object... args) {
        try { return Optional.of(jdbcTemplate.queryForMap(sql, args)); }
        catch (EmptyResultDataAccessException ex) { return Optional.empty(); }
    }
    public List<Map<String,Object>> query(String sql, Object... args) { return jdbcTemplate.queryForList(sql, args); }
    @Transactional
    public Map<String,Object> create(String schema, String table, Map<String,Object> body) {
        Map<String,Object> data = clean(body);
        if (AuthContext.userId() != null && hasColumn(schema, table, "created_user_id")) { data.putIfAbsent("created_user_id", AuthContext.userId()); data.putIfAbsent("created_username", AuthContext.username()); }
        if (data.isEmpty()) throw new ResponseStatusException(HttpStatus.BAD_REQUEST, "Request body must not be empty");
        // Ensure we have an id so we can return the created row on DBs that don't support RETURNING
        data.putIfAbsent("id", UUID.randomUUID().toString());
        String cols = String.join(",", data.keySet());
        String params = data.keySet().stream().map(k -> "?").collect(Collectors.joining(","));
        Object[] args = data.values().stream().map(this::convert).toArray();
        String sql = "insert into " + schema + "." + table + " (" + cols + ") values (" + params + ") returning *";
        try {
            return jdbcTemplate.queryForMap(sql, args);
        } catch (org.springframework.jdbc.BadSqlGrammarException ex) {
            // Fallback for databases that don't support RETURNING
            jdbcTemplate.update("insert into " + schema + "." + table + " (" + cols + ") values (" + params + ")", args);
            return findById(schema, table, UUID.fromString(String.valueOf(data.get("id"))));
        }
    }
    @Transactional
    public Map<String,Object> update(String schema, String table, UUID id, Map<String,Object> body) {
        Map<String,Object> data = clean(body); data.remove("id");
        if (AuthContext.userId() != null && hasColumn(schema, table, "updated_user_id")) { data.putIfAbsent("updated_user_id", AuthContext.userId()); data.putIfAbsent("updated_username", AuthContext.username()); }
        if (data.isEmpty()) return findById(schema, table, id);
        String set = data.keySet().stream().map(k -> k + "=?").collect(Collectors.joining(","));
        List<Object> args = data.values().stream().map(this::convert).collect(Collectors.toCollection(ArrayList::new)); args.add(id);
        String sql = "update " + schema + "." + table + " set " + set + " where id=? returning *";
        try {
            return jdbcTemplate.queryForMap(sql, args.toArray());
        } catch (org.springframework.jdbc.BadSqlGrammarException ex) {
            jdbcTemplate.update("update " + schema + "." + table + " set " + set + " where id=?", args.toArray());
            return findById(schema, table, id);
        }
    }
    @Transactional
    public void delete(String schema, String table, UUID id) { if (jdbcTemplate.update("delete from " + schema + "." + table + " where id=?", id) == 0) throw new ResponseStatusException(HttpStatus.NOT_FOUND, table + " not found: " + id); }
    @Transactional
    public Map<String,Object> execute(String sql, Object... args) { return jdbcTemplate.queryForMap(sql, Arrays.stream(args).map(this::convert).toArray()); }
    private boolean hasColumn(String schema, String table, String column) { return Boolean.TRUE.equals(jdbcTemplate.queryForObject("select exists (select 1 from information_schema.columns where table_schema=? and table_name=? and column_name=?)", Boolean.class, schema, table, column)); }
    private Map<String,Object> clean(Map<String,Object> input) { Map<String,Object> out = new LinkedHashMap<>(); if (input!=null) input.forEach((k,v)->{ if(v!=null && k.matches("[a-zA-Z_][a-zA-Z0-9_]*")) out.put(k,v); }); return out; }
    private Object convert(Object v) { if (v instanceof String s) { if (s.matches("[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}")) return UUID.fromString(s); if (s.matches("\\d{4}-\\d{2}-\\d{2}")) return Date.valueOf(LocalDate.parse(s)); } return v; }
}

@RestControllerAdvice
class ApiExceptionHandler {
    @ExceptionHandler(Exception.class)
    ResponseEntity<Map<String,Object>> handle(Exception ex) {
        HttpStatus status = HttpStatus.INTERNAL_SERVER_ERROR; String message = ex.getMessage();
        if (ex instanceof ResponseStatusException rse) { status = HttpStatus.valueOf(rse.getStatusCode().value()); message = rse.getReason(); }
        return ResponseEntity.status(status).body(Map.of("timestamp", LocalDateTime.now().toString(), "status", status.value(), "error", status.getReasonPhrase(), "message", message == null ? "Unexpected error" : message));
    }
}
