
package com.group2.lending.risk;

import com.group2.lending.risk.common.GenericJdbcRepository;
import com.group2.lending.risk.common.ValidationSupport;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.*;

@RestController
@RequestMapping("/api/v1")
public class WorkflowController {
    private static final String SCHEMA = "risk_svc";
    private static final String TABLE = "risk_assessments";
    private final GenericJdbcRepository repo;
    public WorkflowController(GenericJdbcRepository repo) { this.repo = repo; }

    @GetMapping("/risk-assessments") public List<Map<String,Object>> all() { return repo.findAll(SCHEMA, TABLE); }
    @GetMapping("/risk-assessments/{id}") public Map<String,Object> one(@PathVariable UUID id) { return repo.findById(SCHEMA, TABLE, id); }
    @PostMapping("/risk-assessments") @ResponseStatus(HttpStatus.CREATED) public Map<String,Object> create(@RequestBody Map<String,Object> body) { ValidationSupport.body(body); ValidationSupport.require(body,"application_id"); ValidationSupport.require(body,"customer_id"); body.putIfAbsent("status","PENDING"); return repo.create(SCHEMA, TABLE, body); }
    @PutMapping("/risk-assessments/{id}") public Map<String,Object> update(@PathVariable UUID id, @RequestBody Map<String,Object> body) { return repo.update(SCHEMA, TABLE, id, body); }
    @DeleteMapping("/risk-assessments/{id}") @ResponseStatus(HttpStatus.NO_CONTENT) public void delete(@PathVariable UUID id) { repo.delete(SCHEMA, TABLE, id); }

    
    @PostMapping("/risk-assessments/{id}/evaluate")
    public Map<String,Object> evaluate(@PathVariable UUID id) {
        ValidationSupport.requireCurrentStatus(one(id).get("status"), "risk assessment", "PENDING");
        Map<String,Object> risk = repo.update(SCHEMA, TABLE, id, new java.util.LinkedHashMap<>(Map.of("risk_level","LOW", "decision","APPROVE", "status","COMPLETED", "reason","Demo AML/Fraud/Policy passed", "assessed_at", java.sql.Timestamp.valueOf(java.time.LocalDateTime.now()))));
        repo.execute("insert into risk_svc.risk_rule_results(risk_assessment_id,rule_code,rule_name,rule_category,result,score,reason) values (?,?,?,?,?,?,?) returning *", id, "DEMO_POLICY", "Demo policy", "POLICY", "PASS", new BigDecimal("95"), "Passed");
        return risk;
    }


    private String seq(String prefix) { return prefix + "-" + System.currentTimeMillis(); }
}
