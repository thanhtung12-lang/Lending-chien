
package com.group2.lending.lms;

import com.group2.lending.lms.common.GenericJdbcRepository;
import com.group2.lending.lms.common.ValidationSupport;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.*;

@RestController
@RequestMapping("/api/v1")
public class WorkflowController {
    private static final String SCHEMA = "lms_svc";
    private static final String TABLE = "loan_accounts";
    private final GenericJdbcRepository repo;
    public WorkflowController(GenericJdbcRepository repo) { this.repo = repo; }

    @GetMapping("/loan-accounts") public List<Map<String,Object>> all() { return repo.findAll(SCHEMA, TABLE); }
    @GetMapping("/loan-accounts/{id}") public Map<String,Object> one(@PathVariable UUID id) { return repo.findById(SCHEMA, TABLE, id); }
    @PostMapping("/loan-accounts") @ResponseStatus(HttpStatus.CREATED) public Map<String,Object> create(@RequestBody Map<String,Object> body) { ValidationSupport.body(body); ValidationSupport.require(body,"application_id"); ValidationSupport.require(body,"customer_id"); ValidationSupport.require(body,"product_id"); ValidationSupport.requirePositiveDecimal(body,"principal_amount"); ValidationSupport.requirePositiveInt(body,"tenor_months"); body.putIfAbsent("contract_id", UUID.randomUUID().toString()); body.putIfAbsent("loan_account_no", seq("LN")); body.putIfAbsent("currency","VND"); body.putIfAbsent("status","ACTIVE"); body.putIfAbsent("outstanding_principal", body.getOrDefault("principal_amount",0)); body.putIfAbsent("start_date", java.sql.Date.valueOf(java.time.LocalDate.now())); return repo.create(SCHEMA, TABLE, body); }
    @PutMapping("/loan-accounts/{id}") public Map<String,Object> update(@PathVariable UUID id, @RequestBody Map<String,Object> body) { return repo.update(SCHEMA, TABLE, id, body); }
    @DeleteMapping("/loan-accounts/{id}") @ResponseStatus(HttpStatus.NO_CONTENT) public void delete(@PathVariable UUID id) { repo.delete(SCHEMA, TABLE, id); }

    
    @GetMapping("/loan-accounts/{id}/schedules")
    public Map<String,Object> schedules(@PathVariable UUID id) {
        Map<String,Object> account = one(id);
        ValidationSupport.requireCurrentStatus(account.get("status"), "loan account", "ACTIVE");
        Optional<Map<String,Object>> schedule = repo.findOne("select * from lms_svc.loan_schedules where loan_account_id=? limit 1", id);
        Map<String,Object> sch = schedule.orElseGet(() -> repo.execute("insert into lms_svc.loan_schedules(loan_account_id,schedule_no,repayment_frequency,total_periods,schedule_type) values (?,?,?,?,?) returning *", id, seq("SCH"), "MONTHLY", account.getOrDefault("tenor_months", 12), "EQUAL_PRINCIPAL"));
        List<Map<String,Object>> items = repo.query("select * from lms_svc.loan_schedule_items where loan_account_id=? order by period_no", id);
        if (items.isEmpty()) {
            int periods = Integer.parseInt(String.valueOf(account.getOrDefault("tenor_months", 12))); BigDecimal principal = new BigDecimal(String.valueOf(account.getOrDefault("principal_amount", "0"))); BigDecimal due = principal.divide(new BigDecimal(periods), 2, java.math.RoundingMode.HALF_UP);
            for (int i=1;i<=periods;i++) repo.execute("insert into lms_svc.loan_schedule_items(schedule_id,loan_account_id,period_no,due_date,principal_due,interest_due,total_due,remaining_amount,status) values (?,?,?,?,?,?,?,?,?) returning *", sch.get("id"), id, i, java.sql.Date.valueOf(java.time.LocalDate.now().plusMonths(i)), due, new BigDecimal("0"), due, due, "UNPAID");
            items = repo.query("select * from lms_svc.loan_schedule_items where loan_account_id=? order by period_no", id);
        }
        return Map.of("account", account, "schedule", sch, "items", items);
    }


    private String seq(String prefix) { return prefix + "-" + System.currentTimeMillis(); }
}
