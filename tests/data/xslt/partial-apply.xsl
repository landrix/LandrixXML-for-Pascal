<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" exclude-result-prefixes="xs f">
<xsl:key name="k" match="a" use="@x"/>
<xsl:function name="f:add" as="xs:integer"><xsl:param name="a" as="xs:integer"/><xsl:param name="b" as="xs:integer"/><xsl:sequence select="$a + $b"/></xsl:function>
<xsl:template match="/">
<o>
<a><xsl:value-of select="f:add(?, 10)(5), f:add(1, ?) instance of function(xs:integer) as xs:integer, 5 => f:add(2)"/></a>
<b><xsl:value-of select="count(key('k', ?)('1')), key('k', ?, /)('2')/@x"/></b>
<c><xsl:value-of select="format-number(?, '0.0')(1), format-number(2, ?)('#.00')"/></c>
<d><xsl:value-of select="generate-id(?)(/) = generate-id(/), function-arity(format-date(?, ?))"/></d>
<xsl:analyze-string select="'abc'" regex="(b)"><xsl:matching-substring><e><xsl:value-of select="'[', regex-group(?)(1), ']'"/></e></xsl:matching-substring></xsl:analyze-string>
<xsl:analyze-string select="'abc'" regex="(b)"><xsl:matching-substring><f><xsl:value-of select="1 => regex-group()"/></f></xsl:matching-substring></xsl:analyze-string>
<xsl:for-each-group select="1, 2, 2" group-by="."><g><xsl:value-of select="current-grouping-key() => string()"/></g></xsl:for-each-group>
<h><xsl:value-of select="function-available(?)('f:add'), element-available(?)('xsl:value-of')"/></h>
<i><xsl:value-of select="(1 to 3) => sum() => format-number('0.00')"/></i>
<j><xsl:value-of select="let $f := f:add(?, ?) return $f(?, 1)(2)"/></j>
</o>
</xsl:template>
</xsl:stylesheet>
