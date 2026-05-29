
package com.group2.lending.disbursement;

import com.group2.lending.disbursement.common.GenericJdbcRepository;
import com.group2.lending.disbursement.common.ValidationSupport;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.*;

@RestController
@RequestMapping("/api/v1")
public class WorkflowController {
    private static final String SCHEMA = "disbursement_svc";
    private static final String TABLE = "disbursement_requests";
    private final GenericJdbcRepository repo;
    public WorkflowController(GenericJdbcRepository repo) { this.repo = repo; }

    @GetMapping("/disbursements") public List<Map<String,Object>> all() { return repo.findAll(SCHEMA, TABLE); }
    @GetMapping("/disbursements/{id}") public Map<String,Object> one(@PathVariable UUID id) { return repo.findById(SCHEMA, TABLE, id); }
    @PostMapping("/disbursements") @ResponseStatus(HttpStatus.CREATED) public Map<String,Object> create(@RequestBody Map<String,Object> body) { ValidationSupport.body(body); ValidationSupport.require(body,"application_id"); ValidationSupport.require(body,"contract_id"); ValidationSupport.require(body,"customer_id"); ValidationSupport.requirePositiveDecimal(body,"amount"); body.putIfAbsent("disbursement_no", seq("DIS")); body.putIfAbsent("currency","VND"); body.putIfAbsent("disbursement_method","BANK_TRANSFER"); body.putIfAbsent("status","PENDING"); return repo.create(SCHEMA, TABLE, body); }
    @PutMapping("/disbursements/{id}") public Map<String,Object> update(@PathVariable UUID id, @RequestBody Map<String,Object> body) { return repo.update(SCHEMA, TABLE, id, body); }
    @DeleteMapping("/disbursements/{id}") @ResponseStatus(HttpStatus.NO_CONTENT) public void delete(@PathVariable UUID id) { repo.delete(SCHEMA, TABLE, id); }

    
    @PostMapping("/disbursements/{id}/execute")
    public Map<String,Object> execute(@PathVariable UUID id) {
        Map<String,Object> dis = one(id);
        ValidationSupport.requireCurrentStatus(dis.get("status"), "disbursement", "PENDING");
        repo.execute("insert into disbursement_svc.disbursement_transactions(disbursement_id,core_ref_no,payment_ref_no,transaction_status,response_code,response_message,transaction_time) values (?,?,?,?,?,?,?) returning *", id, seq("CORE"), seq("PAY"), "SUCCESS", "00", "Demo disbursement success", java.sql.Timestamp.valueOf(java.time.LocalDateTime.now()));
        return repo.update(SCHEMA, TABLE, id, new java.util.LinkedHashMap<>(Map.of("status","COMPLETED", "completed_at", java.sql.Timestamp.valueOf(java.time.LocalDateTime.now()))));
    }


    private String seq(String prefix) { return prefix + "-" + System.currentTimeMillis(); }
}
