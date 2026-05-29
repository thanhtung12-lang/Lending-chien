
package com.group2.lending.customer;

import com.group2.lending.customer.common.GenericJdbcRepository;
import com.group2.lending.customer.common.ValidationSupport;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.*;

@RestController
@RequestMapping({"/api/v1", "/"})
public class WorkflowController {
    private static final String SCHEMA = "customer_svc";
    private static final String TABLE = "customers";
    private final GenericJdbcRepository repo;
    public WorkflowController(GenericJdbcRepository repo) { this.repo = repo; }

    @GetMapping("/customers")
    public Object all(@RequestParam(required=false, name="national_id") String nationalIdSnake,
                      @RequestParam(required=false) String nationalId,
                      @RequestParam(required=false, defaultValue="false") boolean exists) {
        String lookupNationalId = nationalIdSnake != null ? nationalIdSnake : nationalId;
        if (lookupNationalId != null && !lookupNationalId.isBlank()) {
            List<Map<String,Object>> customers = repo.query("select * from customer_svc.customers where national_id=?", lookupNationalId);
            if (exists) {
                Map<String,Object> response = new LinkedHashMap<>();
                response.put("exists", !customers.isEmpty());
                response.put("national_id", lookupNationalId);
                response.put("customer", customers.isEmpty() ? null : customers.get(0));
                return response;
            }
            return customers;
        }
        return repo.findAll(SCHEMA, TABLE);
    }
    @GetMapping("/customers/{id}") public Map<String,Object> one(@PathVariable UUID id) { return repo.findById(SCHEMA, TABLE, id); }
    @PostMapping("/customers") @ResponseStatus(HttpStatus.CREATED) public Map<String,Object> create(@RequestBody Map<String,Object> body) {
        normalizeCustomerPayload(body);
        ValidationSupport.body(body);
        ValidationSupport.require(body, "full_name");
        ValidationSupport.require(body, "national_id");
        ValidationSupport.require(body, "phone_number");
        body.putIfAbsent("customer_type","INDIVIDUAL");
        ValidationSupport.requireEnum("customer_type", body.get("customer_type"), "INDIVIDUAL", "SME", "CORPORATE");
        Object nationalId = body == null ? null : body.get("national_id");
        if (nationalId instanceof String value && !value.isBlank() && !repo.query("select id from customer_svc.customers where national_id=?", value).isEmpty()) {
            throw new ResponseStatusException(HttpStatus.CONFLICT, "Customer already exists with national_id: " + value);
        }
        body.putIfAbsent("status","ACTIVE");
        body.putIfAbsent("cif_no", seq("CIF"));
        return repo.create(SCHEMA, TABLE, body);
    }

    private void normalizeCustomerPayload(Map<String,Object> body) {
        if (body == null) return;
        if (!body.containsKey("full_name") && body.containsKey("name")) body.put("full_name", body.get("name"));
        if (!body.containsKey("full_name") && body.containsKey("fullName")) body.put("full_name", body.get("fullName"));
        if (!body.containsKey("national_id") && body.containsKey("nationalId")) body.put("national_id", body.get("nationalId"));
        if (!body.containsKey("national_id") && body.containsKey("id_card")) body.put("national_id", body.get("id_card"));
        if (!body.containsKey("phone_number") && body.containsKey("phone")) body.put("phone_number", body.get("phone"));
        if (!body.containsKey("phone_number") && body.containsKey("phoneNumber")) body.put("phone_number", body.get("phoneNumber"));
        if (!body.containsKey("email") && body.containsKey("emailAddress")) body.put("email", body.get("emailAddress"));
        if (!body.containsKey("email") && body.containsKey("email_address")) body.put("email", body.get("email_address"));
    }
    @PutMapping("/customers/{id}") public Map<String,Object> update(@PathVariable UUID id, @RequestBody Map<String,Object> body) { return repo.update(SCHEMA, TABLE, id, body); }
    @DeleteMapping("/customers/{id}") @ResponseStatus(HttpStatus.NO_CONTENT) public void delete(@PathVariable UUID id) { repo.delete(SCHEMA, TABLE, id); }

    
    @GetMapping("/customers/search")
    public List<Map<String,Object>> search(@RequestParam(required=false, name="national_id") String nationalIdSnake, @RequestParam(required=false) String nationalId, @RequestParam(required=false) String phoneNumber) {
        String lookupNationalId = nationalIdSnake != null ? nationalIdSnake : nationalId;
        if (lookupNationalId != null) return repo.query("select * from customer_svc.customers where national_id=?", lookupNationalId);
        if (phoneNumber != null) return repo.query("select * from customer_svc.customers where phone_number=?", phoneNumber);
        return repo.findAll(SCHEMA, TABLE);
    }


    private String seq(String prefix) { return prefix + "-" + System.currentTimeMillis(); }
}
