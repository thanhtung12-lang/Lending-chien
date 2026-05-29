
package com.group2.lending.approval;

import com.group2.lending.approval.common.GenericJdbcRepository;
import com.group2.lending.approval.common.ValidationSupport;
import com.group2.lending.approval.common.AuthContext;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.*;

@RestController
@RequestMapping("/api/v1")
public class WorkflowController {
    private static final String SCHEMA = "approval_svc";
    private static final String TABLE = "approval_requests";
    private final GenericJdbcRepository repo;
    public WorkflowController(GenericJdbcRepository repo) { this.repo = repo; }

    @GetMapping("/approval-requests") public List<Map<String,Object>> all() { return repo.findAll(SCHEMA, TABLE); }
    @GetMapping("/approval-requests/{id}") public Map<String,Object> one(@PathVariable UUID id) { return repo.findById(SCHEMA, TABLE, id); }
    @PostMapping("/approval-requests") @ResponseStatus(HttpStatus.CREATED) public Map<String,Object> create(@RequestBody Map<String,Object> body) { ValidationSupport.body(body); ValidationSupport.require(body,"application_id"); ValidationSupport.requirePositiveDecimal(body,"requested_amount"); body.putIfAbsent("approval_no", seq("APR")); body.putIfAbsent("current_step",1); body.putIfAbsent("total_steps",1); body.putIfAbsent("status","PENDING"); return repo.create(SCHEMA, TABLE, body); }
    @PutMapping("/approval-requests/{id}") public Map<String,Object> update(@PathVariable UUID id, @RequestBody Map<String,Object> body) { return repo.update(SCHEMA, TABLE, id, body); }
    @DeleteMapping("/approval-requests/{id}") @ResponseStatus(HttpStatus.NO_CONTENT) public void delete(@PathVariable UUID id) { repo.delete(SCHEMA, TABLE, id); }

    
    @PostMapping("/approval-requests/{id}/actions")
    public Map<String,Object> action(@PathVariable UUID id, @RequestBody Map<String,Object> body) {
        ValidationSupport.body(body);
        if (!AuthContext.hasRole("CREDIT_MANAGER")) ValidationSupport.conflict("Only CREDIT_MANAGER can approve/reject loan applications");
        ValidationSupport.requireCurrentStatus(one(id).get("status"), "approval request", "PENDING");
        String action = String.valueOf(body.getOrDefault("action","APPROVE"));
        ValidationSupport.requireEnum("action", action, "APPROVE", "REJECT");
        Map<String,Object> step = repo.findOne("select * from approval_svc.approval_steps where approval_request_id=? order by step_no limit 1", id).orElseGet(() -> repo.execute("insert into approval_svc.approval_steps(approval_request_id,step_no,step_name,approver_role,status,assigned_at) values (?,?,?,?,?,?) returning *", id, 1, "Demo approval", "CREDIT_MANAGER", "WAITING", java.sql.Timestamp.valueOf(java.time.LocalDateTime.now())));
        repo.execute("insert into approval_svc.approval_actions(approval_step_id,approval_request_id,action,comment,acted_by) values (?,?,?,?,?) returning *", step.get("id"), id, action, body.getOrDefault("comment","Approved in demo"), body.getOrDefault("acted_by","demo-approver"));
        repo.update("approval_svc", "approval_steps", (UUID)step.get("id"), new java.util.LinkedHashMap<>(Map.of("status", action.equals("APPROVE") ? "APPROVED" : "REJECTED", "completed_at", java.sql.Timestamp.valueOf(java.time.LocalDateTime.now()))));
        return repo.update(SCHEMA, TABLE, id, new java.util.LinkedHashMap<>(Map.of("status", action.equals("APPROVE") ? "APPROVED" : "REJECTED", "completed_at", java.sql.Timestamp.valueOf(java.time.LocalDateTime.now()))));
    }


    private String seq(String prefix) { return prefix + "-" + System.currentTimeMillis(); }
}
