<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
  xmlns:a="urn:acc" exclude-result-prefixes="#all">
<!-- xsl:accumulator (XSLT 3.0 18.2): the values before and after the descendants of every node;
     the last rule that matches, phase end, a sequence constructor, the conversion to the type; a
     value of any kind without a type; a global variable; the name as a QName or an EQName -->
<xsl:accumulator name="fig" as="xs:integer" initial-value="0">
  <xsl:accumulator-rule match="chap" select="0"/>
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
</xsl:accumulator>
<xsl:accumulator name="a:sum" as="xs:double" initial-value="xs:untypedAtomic('3')">
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
  <xsl:accumulator-rule match="fig[@alt]" select="$value + 10"/>
  <xsl:accumulator-rule match="fig | text()" phase="end"><xsl:sequence select="$value * 2"/></xsl:accumulator-rule>
</xsl:accumulator>
<xsl:accumulator name="seen" initial-value="name(*)">
  <xsl:accumulator-rule match="fig" select="$value, position(), last(), string(current()/@alt)"/>
  <xsl:accumulator-rule match="chap[2]" phase="end"/>
</xsl:accumulator>
<xsl:accumulator name="last" initial-value="()">
  <xsl:accumulator-rule match="fig" phase=" start " select="."/>
</xsl:accumulator>
<xsl:accumulator name="words" as="xs:string*" initial-value="()" streamable="no">
  <xsl:accumulator-rule match="text()">
    <xsl:variable name="w" select="upper-case(.)"/>
    <xsl:sequence select="$value, $w"/>
  </xsl:accumulator-rule>
</xsl:accumulator>
<xsl:mode use-accumulators="#all"/>
<xsl:variable name="g" select="accumulator-after('fig')"/>
<xsl:template match="/">
  <out g="{$g}">
    <xsl:for-each select="descendant-or-self::node()">
      <n k="{name()}" b="{accumulator-before('fig')}" a="{accumulator-after('fig')}"
        sb="{accumulator-before('a:sum')}" sa="{accumulator-after(' Q{urn:acc}sum ')}"/>
    </xsl:for-each>
    <type><xsl:value-of select="accumulator-after('a:sum') instance of xs:double,
      accumulator-before('fig') instance of xs:integer"/></type>
    <seen><xsl:value-of select="(//fig)[last()]/accumulator-after('seen')" separator="|"/></seen>
    <seen-end c="{count(accumulator-after('seen'))}" d="{count(doc/accumulator-before('seen'))}"/>
    <last><xsl:copy-of select="accumulator-after('last')"/></last>
    <words><xsl:value-of select="accumulator-after('words')" separator="|"/></words>
  </out>
</xsl:template>
</xsl:stylesheet>
