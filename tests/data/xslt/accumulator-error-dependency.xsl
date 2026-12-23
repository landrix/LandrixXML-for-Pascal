<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
  exclude-result-prefixes="#all">
<!-- a dynamic error in an accumulator (XSLT 3.0 18.2.5): accumulator-before() and
     accumulator-after() raise it for the values that depend on the failed computation, which are
     the value of the failing visit and those of all later visits (each value comes from the one
     before it). rule: the values before the failing rule (fig alt="c") stay; reset: also a later
     rule that does not read $value (chap) gives no value again (as the W3C case accumulator-056
     expects for the initial value); post: a failing rule of the second visit leaves the value of
     the first; initial, initial-reset: an error of the initial value is in every value; type: a
     value that cannot be converted to the type; body: a rule with a sequence constructor; never:
     an accumulator nobody asks for fails without an error (Saxon difference
     accumulator-error-dependency: Saxon raises the error for every node of the tree; our result
     in accumulator-error-dependency.ours) -->
<xsl:accumulator name="rule" initial-value="0">
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
  <xsl:accumulator-rule match="fig[@alt = 'c']" select="$value div 0"/>
</xsl:accumulator>
<xsl:accumulator name="reset" initial-value="0">
  <xsl:accumulator-rule match="chap" select="0"/>
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
  <xsl:accumulator-rule match="fig[@alt = 'a']" select="$value idiv 0"/>
</xsl:accumulator>
<xsl:accumulator name="post" initial-value="0">
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
  <xsl:accumulator-rule match="chap[1]" phase="end" select="error(xs:QName('err:FOER0000'), 'end')"/>
</xsl:accumulator>
<xsl:accumulator name="initial" initial-value="1 div 0">
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
</xsl:accumulator>
<xsl:accumulator name="initial-reset" initial-value="1 div 0">
  <xsl:accumulator-rule match="chap[2]" select="10"/>
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
</xsl:accumulator>
<xsl:accumulator name="type" as="xs:integer" initial-value="0">
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
  <xsl:accumulator-rule match="fig[@alt = 'c']" select="data(@alt)"/>
  <xsl:accumulator-rule match="fig[@alt = 'd']" select="7"/>
</xsl:accumulator>
<xsl:accumulator name="body" initial-value="0">
  <xsl:accumulator-rule match="fig"><xsl:sequence select="$value + 1"/></xsl:accumulator-rule>
  <xsl:accumulator-rule match="fig[@alt = 'c']"><xsl:sequence select="$value div 0"/></xsl:accumulator-rule>
</xsl:accumulator>
<xsl:accumulator name="never" initial-value="1 div 0">
  <xsl:accumulator-rule match="fig" select="$value div 0"/>
</xsl:accumulator>
<xsl:mode use-accumulators="#all"/>
<xsl:template name="show">
  <xsl:param name="name"/>
  <xsl:element name="{$name}">
    <xsl:for-each select="/, //chap, //fig, /">
      <n node="{name()}{@alt}">
        <xsl:attribute name="before"><xsl:try><xsl:value-of select="accumulator-before($name)"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></xsl:attribute>
        <xsl:attribute name="after"><xsl:try><xsl:value-of select="accumulator-after($name)"/><xsl:catch errors="*"><xsl:value-of select="local-name-from-QName($err:code)"/></xsl:catch></xsl:try></xsl:attribute>
      </n>
    </xsl:for-each>
  </xsl:element>
</xsl:template>
<xsl:template match="/">
  <out>
    <xsl:for-each select="'rule', 'reset', 'post', 'initial', 'initial-reset', 'type', 'body'">
      <xsl:variable name="name" select="."/>
      <xsl:for-each select="$doc">
        <xsl:call-template name="show"><xsl:with-param name="name" select="$name"/></xsl:call-template>
      </xsl:for-each>
    </xsl:for-each>
  </out>
</xsl:template>
<xsl:variable name="doc" select="/"/>
</xsl:stylesheet>
