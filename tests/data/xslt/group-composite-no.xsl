<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- composite="no" (and its other spellings): one group per value; composite="no" also with
     group-starting-with -->
<xsl:key name="k" match="i" use="@a, @b" composite="no"/>
<xsl:key name="k2" match="i" use="@a" composite="false"/>
<xsl:template match="/"><out><a><xsl:for-each-group select="1 to 3" group-by="(. mod 2, 5)" composite="0"><xsl:value-of
  select="current-grouping-key(), '/'"/></xsl:for-each-group></a><b><xsl:value-of select="key('k', 'y')"/></b><c><xsl:value-of
  select="key('k2', 'x')"/></c><d><xsl:for-each-group select="*/*" group-starting-with="i[@a = 'y']"
  composite="no"><xsl:value-of select="count(current-group())"/></xsl:for-each-group></d></out></xsl:template>
</xsl:stylesheet>
