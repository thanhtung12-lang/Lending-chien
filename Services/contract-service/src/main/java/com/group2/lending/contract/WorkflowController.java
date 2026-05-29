
package com.group2.lending.contract;

import com.group2.lending.contract.common.GenericJdbcRepository;
import com.group2.lending.contract.common.ValidationSupport;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.*;

@RestController
@RequestMapping("/api/v1")
public class WorkflowController {
    private static final String SCHEMA = "contract_svc";
    private static final String TABLE = "loan_contracts";
    private final GenericJdbcRepository repo;
    public WorkflowController(GenericJdbcRepository repo) { this.repo = repo; }

    @GetMapping("/contracts") public List<Map<String,Object>> all() { return repo.findAll(SCHEMA, TABLE); }
    @GetMapping("/contracts/{id}") public Map<String,Object> one(@PathVariable UUID id) { return repo.findById(SCHEMA, TABLE, id); }
    @PostMapping("/contracts") @ResponseStatus(HttpStatus.CREATED) public Map<String,Object> create(@RequestBody Map<String,Object> body) { ValidationSupport.body(body); ValidationSupport.require(body,"application_id"); ValidationSupport.require(body,"customer_id"); ValidationSupport.requirePositiveDecimal(body,"loan_amount"); ValidationSupport.requirePositiveInt(body,"tenor_months"); ValidationSupport.requirePositiveDecimal(body,"interest_rate"); body.putIfAbsent("contract_no", seq("CTR")); body.putIfAbsent("currency","VND"); body.putIfAbsent("status","DRAFT"); body.putIfAbsent("contract_date", java.sql.Date.valueOf(java.time.LocalDate.now())); body.putIfAbsent("generated_at", java.sql.Timestamp.valueOf(java.time.LocalDateTime.now())); return repo.create(SCHEMA, TABLE, body); }
    @PutMapping("/contracts/{id}") public Map<String,Object> update(@PathVariable UUID id, @RequestBody Map<String,Object> body) { return repo.update(SCHEMA, TABLE, id, body); }
    @DeleteMapping("/contracts/{id}") @ResponseStatus(HttpStatus.NO_CONTENT) public void delete(@PathVariable UUID id) { repo.delete(SCHEMA, TABLE, id); }

    
    @PostMapping("/contracts/{id}/signatures")
    public Map<String,Object> sign(@PathVariable UUID id, @RequestBody(required=false) Map<String,Object> body) {
        if (body == null) body = new HashMap<>();
        ValidationSupport.requireCurrentStatus(one(id).get("status"), "contract", "DRAFT");
        repo.update(SCHEMA, TABLE, id, new java.util.LinkedHashMap<>(Map.of("status","SIGNED", "signed_at", java.sql.Timestamp.valueOf(java.time.LocalDateTime.now()))));
        return repo.execute("insert into contract_svc.contract_signatures(contract_id,signer_type,signer_id,signer_name,signature_method,signature_status,signed_at) values (?,?,?,?,?,?,?) returning *", id, body.getOrDefault("signer_type","CUSTOMER"), body.getOrDefault("signer_id","demo"), body.getOrDefault("signer_name","Demo Customer"), body.getOrDefault("signature_method","OTP"), "SIGNED", java.sql.Timestamp.valueOf(java.time.LocalDateTime.now()));
    }


    private String seq(String prefix) { return prefix + "-" + System.currentTimeMillis(); }
}
