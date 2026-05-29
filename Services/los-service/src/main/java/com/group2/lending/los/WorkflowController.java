
package com.group2.lending.los;

import com.group2.lending.los.common.GenericJdbcRepository;
import com.group2.lending.los.common.ValidationSupport;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.*;

@RestController
@RequestMapping("/api/v1")
public class WorkflowController {
    private static final String SCHEMA = "los_svc";
    private static final String TABLE = "loan_applications";
    private final GenericJdbcRepository repo;
    public WorkflowController(GenericJdbcRepository repo) { this.repo = repo; }

    @GetMapping("/loan-applications") public List<Map<String,Object>> all() { return repo.findAll(SCHEMA, TABLE); }
    @GetMapping("/loan-applications/{id}") public Map<String,Object> one(@PathVariable UUID id) { return repo.findById(SCHEMA, TABLE, id); }
    @PostMapping("/loan-applications") @ResponseStatus(HttpStatus.CREATED) public Map<String,Object> create(@RequestBody Map<String,Object> body) { ValidationSupport.body(body); ValidationSupport.require(body,"customer_id"); ValidationSupport.require(body,"product_id"); ValidationSupport.requirePositiveDecimal(body,"requested_amount"); ValidationSupport.requirePositiveInt(body,"requested_tenor_months"); body.putIfAbsent("application_no", seq("APP")); body.putIfAbsent("channel","BRANCH"); body.putIfAbsent("currency","VND"); body.putIfAbsent("status","DRAFT"); return repo.create(SCHEMA, TABLE, body); }
    @PutMapping("/loan-applications/{id}") public Map<String,Object> update(@PathVariable UUID id, @RequestBody Map<String,Object> body) { return repo.update(SCHEMA, TABLE, id, body); }
    @DeleteMapping("/loan-applications/{id}") @ResponseStatus(HttpStatus.NO_CONTENT) public void delete(@PathVariable UUID id) { repo.delete(SCHEMA, TABLE, id); }

    
    @PostMapping("/loan-applications/{id}/submit")
    public Map<String,Object> submit(@PathVariable UUID id) {
        Map<String,Object> before = one(id);
        ValidationSupport.requireCurrentStatus(before.get("status"), "loan application", "DRAFT");
        Map<String,Object> updated = repo.update(SCHEMA, TABLE, id, new java.util.LinkedHashMap<>(Map.of("status","SUBMITTED", "submitted_at", java.sql.Timestamp.valueOf(java.time.LocalDateTime.now()))));
        repo.execute("insert into los_svc.loan_application_status_history(application_id, old_status, new_status, reason, changed_by) values (?,?,?,?,?) returning *", id, before.get("status"), "SUBMITTED", "Submitted by user", "demo-user");
        return updated;
    }

    // ── loan_application_notes ──────────────────────────────────────────────
    @GetMapping("/loan-applications/{id}/notes")
    public List<Map<String,Object>> listNotes(@PathVariable UUID id) {
        one(id);
        return repo.query("select * from los_svc.loan_application_notes where application_id=? order by created_at desc", id);
    }
    @PostMapping("/loan-applications/{id}/notes")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String,Object> addNote(@PathVariable UUID id, @RequestBody Map<String,Object> body) {
        one(id);
        ValidationSupport.body(body);
        ValidationSupport.require(body, "note_content");
        body.putIfAbsent("note_type", "GENERAL");
        body.putIfAbsent("created_by", "demo-user");
        Map<String,Object> row = new LinkedHashMap<>();
        row.put("application_id", id.toString());
        row.put("note_type", body.get("note_type"));
        row.put("note_content", body.get("note_content"));
        row.put("created_by", body.get("created_by"));
        return repo.create(SCHEMA, "loan_application_notes", row);
    }
    @PutMapping("/loan-application-notes/{id}")
    public Map<String,Object> updateNote(@PathVariable UUID id, @RequestBody Map<String,Object> body) {
        return repo.update(SCHEMA, "loan_application_notes", id, body);
    }
    @DeleteMapping("/loan-application-notes/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deleteNote(@PathVariable UUID id) { repo.delete(SCHEMA, "loan_application_notes", id); }

    // ── loan_application_conditions ─────────────────────────────────────────
    @GetMapping("/loan-applications/{id}/conditions")
    public List<Map<String,Object>> listConditions(@PathVariable UUID id) {
        one(id);
        return repo.query("select * from los_svc.loan_application_conditions where application_id=? order by created_at", id);
    }
    @PostMapping("/loan-applications/{id}/conditions")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String,Object> addCondition(@PathVariable UUID id, @RequestBody Map<String,Object> body) {
        one(id);
        ValidationSupport.body(body);
        ValidationSupport.require(body, "condition_code");
        body.putIfAbsent("condition_name", body.get("condition_code"));
        body.putIfAbsent("condition_type", "OTHER");
        body.putIfAbsent("is_mandatory", true);
        body.putIfAbsent("is_satisfied", false);
        Map<String,Object> row = new LinkedHashMap<>();
        row.put("application_id", id.toString());
        row.put("condition_code", body.get("condition_code"));
        row.put("condition_name", body.get("condition_name"));
        row.put("condition_type", body.get("condition_type"));
        row.put("is_mandatory", body.get("is_mandatory"));
        row.put("is_satisfied", body.get("is_satisfied"));
        if (body.get("satisfied_at") != null) row.put("satisfied_at", body.get("satisfied_at"));
        return repo.create(SCHEMA, "loan_application_conditions", row);
    }
    @PutMapping("/loan-application-conditions/{id}")
    public Map<String,Object> updateCondition(@PathVariable UUID id, @RequestBody Map<String,Object> body) {
        return repo.update(SCHEMA, "loan_application_conditions", id, body);
    }
    @DeleteMapping("/loan-application-conditions/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deleteCondition(@PathVariable UUID id) { repo.delete(SCHEMA, "loan_application_conditions", id); }

    // ── loan_applicant_snapshot ──────────────────────────────────────────────
    @GetMapping("/loan-applications/{id}/snapshots")
    public List<Map<String,Object>> listSnapshots(@PathVariable UUID id) {
        one(id);
        return repo.query("select * from los_svc.loan_applicant_snapshot where application_id=? order by captured_at desc", id);
    }
    @PostMapping("/loan-applications/{id}/snapshots")
    @ResponseStatus(HttpStatus.CREATED)
    public Map<String,Object> addSnapshot(@PathVariable UUID id, @RequestBody Map<String,Object> body) {
        one(id);
        ValidationSupport.body(body);
        ValidationSupport.require(body, "customer_id");
        body.putIfAbsent("kyc_status", "PENDING");
        body.putIfAbsent("customer_segment", "INDIVIDUAL");
        Map<String,Object> row = new LinkedHashMap<>(body);
        row.put("application_id", id.toString());
        row.put("captured_at", java.sql.Timestamp.valueOf(java.time.LocalDateTime.now()));
        return repo.create(SCHEMA, "loan_applicant_snapshot", row);
    }
    @PutMapping("/loan-application-snapshots/{id}")
    public Map<String,Object> updateSnapshot(@PathVariable UUID id, @RequestBody Map<String,Object> body) {
        return repo.update(SCHEMA, "loan_applicant_snapshot", id, body);
    }
    @DeleteMapping("/loan-application-snapshots/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void deleteSnapshot(@PathVariable UUID id) { repo.delete(SCHEMA, "loan_applicant_snapshot", id); }

    private String seq(String prefix) { return prefix + "-" + System.currentTimeMillis(); }
}
