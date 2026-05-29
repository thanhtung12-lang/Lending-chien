
package com.group2.lending.scoring;

import com.group2.lending.scoring.common.GenericJdbcRepository;
import com.group2.lending.scoring.common.ValidationSupport;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.*;

@RestController
@RequestMapping("/api/v1")
public class WorkflowController {
    private static final String SCHEMA = "scoring_svc";
    private static final String TABLE = "credit_score_requests";
    private final GenericJdbcRepository repo;
    public WorkflowController(GenericJdbcRepository repo) { this.repo = repo; }

    @GetMapping("/credit-scores/requests") public List<Map<String,Object>> all() { return repo.findAll(SCHEMA, TABLE); }
    @GetMapping("/credit-scores/requests/{id}") public Map<String,Object> one(@PathVariable UUID id) { return repo.findById(SCHEMA, TABLE, id); }
    @PostMapping("/credit-scores/requests") @ResponseStatus(HttpStatus.CREATED) public Map<String,Object> create(@RequestBody Map<String,Object> body) { ValidationSupport.body(body); ValidationSupport.require(body,"application_id"); ValidationSupport.require(body,"customer_id"); body.putIfAbsent("request_no", seq("SCR")); body.putIfAbsent("scoring_type","APPLICATION"); body.putIfAbsent("status","PENDING"); return repo.create(SCHEMA, TABLE, body); }
    @PutMapping("/credit-scores/requests/{id}") public Map<String,Object> update(@PathVariable UUID id, @RequestBody Map<String,Object> body) { return repo.update(SCHEMA, TABLE, id, body); }
    @DeleteMapping("/credit-scores/requests/{id}") @ResponseStatus(HttpStatus.NO_CONTENT) public void delete(@PathVariable UUID id) { repo.delete(SCHEMA, TABLE, id); }

    
    @GetMapping("/credit-scores/requests/{id}/result")
    public Map<String,Object> result(@PathVariable UUID id) {
        Map<String,Object> req = one(id);
        ValidationSupport.requireCurrentStatus(req.get("status"), "score request", "PENDING", "COMPLETED");
        Optional<Map<String,Object>> existing = repo.findOne("select * from scoring_svc.credit_score_results where request_id=? limit 1", id);
        if (existing.isPresent()) return existing.get();
        repo.update(SCHEMA, TABLE, id, new java.util.LinkedHashMap<>(Map.of("status","COMPLETED", "completed_at", java.sql.Timestamp.valueOf(java.time.LocalDateTime.now()))));
        return repo.execute("insert into scoring_svc.credit_score_results(request_id,application_id,customer_id,score,score_grade,pd,recommendation,model_code,model_version) values (?,?,?,?,?,?,?,?,?) returning *", id, req.get("application_id"), req.get("customer_id"), 720, "A", new BigDecimal("0.020000"), "APPROVE", "DEMO_SCORE", "1.0");
    }


    private String seq(String prefix) { return prefix + "-" + System.currentTimeMillis(); }
}
