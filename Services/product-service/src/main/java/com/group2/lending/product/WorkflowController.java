
package com.group2.lending.product;

import com.group2.lending.product.common.GenericJdbcRepository;
import com.group2.lending.product.common.ValidationSupport;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.server.ResponseStatusException;
import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.*;

@RestController
@RequestMapping("/api/v1")
public class WorkflowController {
    private static final String SCHEMA = "product_svc";
    private static final String TABLE = "loan_products";
    private final GenericJdbcRepository repo;
    public WorkflowController(GenericJdbcRepository repo) { this.repo = repo; }

    @GetMapping("/loan-products") public List<Map<String,Object>> all() { return repo.findAll(SCHEMA, TABLE); }
    @GetMapping("/loan-products/{id}") public Map<String,Object> one(@PathVariable UUID id) { return repo.findById(SCHEMA, TABLE, id); }
    @PostMapping("/loan-products") @ResponseStatus(HttpStatus.CREATED) public Map<String,Object> create(@RequestBody Map<String,Object> body) { ValidationSupport.body(body); body.putIfAbsent("product_code", seq("PRD")); body.putIfAbsent("product_type","PERSONAL"); body.putIfAbsent("product_name", body.getOrDefault("product_code","Demo Loan")); body.putIfAbsent("min_amount", 1000000); body.putIfAbsent("max_amount", 500000000); body.putIfAbsent("min_tenor_months", 6); body.putIfAbsent("max_tenor_months", 60); body.putIfAbsent("currency","VND"); body.putIfAbsent("status","ACTIVE"); return repo.create(SCHEMA, TABLE, body); }
    @PutMapping("/loan-products/{id}") public Map<String,Object> update(@PathVariable UUID id, @RequestBody Map<String,Object> body) { return repo.update(SCHEMA, TABLE, id, body); }
    @DeleteMapping("/loan-products/{id}") @ResponseStatus(HttpStatus.NO_CONTENT) public void delete(@PathVariable UUID id) { repo.delete(SCHEMA, TABLE, id); }

    
    @PostMapping("/loan-products/{id}/quote")
    public Map<String,Object> quote(@PathVariable UUID id, @RequestBody Map<String,Object> body) {
        Map<String,Object> product = one(id);
        ValidationSupport.requireCurrentStatus(product.get("status"), "product", "ACTIVE");
        ValidationSupport.body(body);
        BigDecimal amount = ValidationSupport.decimal(body.getOrDefault("amount", body.get("requested_amount")), "amount");
        if (amount.compareTo(BigDecimal.ZERO) <= 0) ValidationSupport.bad("amount must be > 0");
        int tenor = Integer.parseInt(String.valueOf(body.getOrDefault("tenor_months", body.getOrDefault("requested_tenor_months", "0"))));
        if (tenor <= 0) ValidationSupport.bad("tenor_months must be > 0");
        BigDecimal minAmount = ValidationSupport.decimal(product.get("min_amount"), "min_amount");
        BigDecimal maxAmount = ValidationSupport.decimal(product.get("max_amount"), "max_amount");
        int minTenor = Integer.parseInt(String.valueOf(product.get("min_tenor_months")));
        int maxTenor = Integer.parseInt(String.valueOf(product.get("max_tenor_months")));
        if (amount.compareTo(minAmount) < 0 || amount.compareTo(maxAmount) > 0) ValidationSupport.bad("amount must be between product min_amount and max_amount");
        if (tenor < minTenor || tenor > maxTenor) ValidationSupport.bad("tenor_months must be between product min_tenor_months and max_tenor_months");
        BigDecimal annualRate = repo.findOne("select annual_rate from product_svc.product_interest_rates where product_id=? and status='ACTIVE' order by effective_from desc limit 1", id).map(m -> (BigDecimal)m.get("annual_rate")).orElse(new BigDecimal("12.0"));
        BigDecimal monthlyRate = annualRate.divide(new BigDecimal("1200"), 10, java.math.RoundingMode.HALF_UP);
        BigDecimal monthlyPayment = amount.multiply(monthlyRate.add(BigDecimal.ONE)).divide(new BigDecimal(tenor), 2, java.math.RoundingMode.HALF_UP);
        return Map.of("product", product, "amount", amount, "tenor_months", tenor, "annual_rate", annualRate, "estimated_monthly_payment", monthlyPayment, "currency", product.get("currency"));
    }


    private String seq(String prefix) { return prefix + "-" + System.currentTimeMillis(); }
}
