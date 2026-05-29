
package com.group2.lending.repayment;

import com.group2.lending.repayment.common.GenericJdbcRepository;
import com.group2.lending.repayment.common.ValidationSupport;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.*;

@RestController
@RequestMapping("/api/v1")
public class WorkflowController {
    private static final String SCHEMA = "repayment_svc";
    private static final String TABLE = "repayment_orders";
    private final GenericJdbcRepository repo;
    public WorkflowController(GenericJdbcRepository repo) { this.repo = repo; }

    @GetMapping("/repayments") public List<Map<String,Object>> all() { return repo.findAll(SCHEMA, TABLE); }
    @GetMapping("/repayments/{id}") public Map<String,Object> one(@PathVariable UUID id) { return repo.findById(SCHEMA, TABLE, id); }
    @PostMapping("/repayments") @ResponseStatus(HttpStatus.CREATED) public Map<String,Object> create(@RequestBody Map<String,Object> body) { ValidationSupport.body(body); ValidationSupport.require(body,"loan_account_id"); ValidationSupport.require(body,"customer_id"); ValidationSupport.requirePositiveDecimal(body,"expected_amount"); body.putIfAbsent("repayment_no", seq("RPM")); body.putIfAbsent("currency","VND"); body.putIfAbsent("payment_method","BANK_TRANSFER"); body.putIfAbsent("status","PENDING"); return repo.create(SCHEMA, TABLE, body); }
    @PutMapping("/repayments/{id}") public Map<String,Object> update(@PathVariable UUID id, @RequestBody Map<String,Object> body) { return repo.update(SCHEMA, TABLE, id, body); }
    @DeleteMapping("/repayments/{id}") @ResponseStatus(HttpStatus.NO_CONTENT) public void delete(@PathVariable UUID id) { repo.delete(SCHEMA, TABLE, id); }

    
    @PostMapping("/repayments/{id}/execute")
    public Map<String,Object> executeRepayment(@PathVariable UUID id, @RequestBody(required=false) Map<String,Object> body) {
        if (body == null) body = new HashMap<>(); Map<String,Object> order = one(id);
        ValidationSupport.requireCurrentStatus(order.get("status"), "repayment order", "PENDING");
        BigDecimal amount = new BigDecimal(String.valueOf(body.getOrDefault("amount", order.get("expected_amount"))));
        if (amount.compareTo(BigDecimal.ZERO) <= 0) ValidationSupport.bad("amount must be > 0");
        BigDecimal expected = ValidationSupport.decimal(order.get("expected_amount"), "expected_amount");
        if (amount.compareTo(expected) > 0) ValidationSupport.bad("amount must be <= expected_amount");
        repo.execute("insert into repayment_svc.repayment_transactions(repayment_order_id,payment_ref_no,core_ref_no,amount,currency,transaction_status,response_code,response_message,transaction_time) values (?,?,?,?,?,?,?,?,?) returning *", id, seq("PAY"), seq("CORE"), amount, order.get("currency"), "SUCCESS", "00", "Demo repayment success", java.sql.Timestamp.valueOf(java.time.LocalDateTime.now()));
        repo.execute("insert into repayment_svc.repayment_allocations(repayment_order_id,loan_account_id,principal_paid,total_allocated) values (?,?,?,?) returning *", id, order.get("loan_account_id"), amount, amount);
        return repo.update(SCHEMA, TABLE, id, new java.util.LinkedHashMap<>(Map.of("status","PAID", "paid_amount", amount, "paid_at", java.sql.Timestamp.valueOf(java.time.LocalDateTime.now()))));
    }


    private String seq(String prefix) { return prefix + "-" + System.currentTimeMillis(); }
}
