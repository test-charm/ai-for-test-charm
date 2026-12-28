package org.testcharm.extensions.dal;

import org.testcharm.dal.DAL;
import org.testcharm.dal.ast.opt.DALOperator;
import org.testcharm.dal.runtime.Data;
import org.testcharm.dal.runtime.Extension;
import org.testcharm.dal.runtime.Operation;
import org.testcharm.dal.runtime.Operators;
import org.testcharm.dal.runtime.RuntimeContextBuilder;

public class OperatorExtension implements Extension {
    @Override
    public void extend(DAL dal) {
        dal.getRuntimeContextBuilder().registerOperator(Operators.MUL, new Operation<Object, Object>() {
            @Override
            public boolean match(Data<?> v1, DALOperator operator, Data<?> v2, RuntimeContextBuilder.DALRuntimeContext context) {
                return v1.instanceOf(String.class) && v2.instanceOf(Integer.class);
            }

            @Override
            public Data<?> operate(Data<Object> v1, DALOperator operator, Data<Object> v2, RuntimeContextBuilder.DALRuntimeContext context) {
                return context.data(((String) v1.value()).repeat((Integer) v2.value()));
            }
        });
    }
}
