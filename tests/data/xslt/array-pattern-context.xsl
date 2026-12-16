<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
<!-- an error in the first predicate on the first a or b; a second
     predicate whose number comes from the context item in an array
     constructor ([.] after "!") is a position, so the later a or b is
     not the first one -->
<xsl:template match="/">
<o><xsl:apply-templates select="r/a"/>|<xsl:apply-templates select="r/b"/>|<xsl:apply-templates select="r/c"/></o>
</xsl:template>
<xsl:template match="a[xs:integer(@k) gt 0][xs:integer(@p) ! data([.])]">
<xsl:value-of select="@k"/>
</xsl:template>
<xsl:template match="b[xs:integer(@n) = 1][data(1 ! [.])]">
<xsl:value-of select="@n"/>
</xsl:template>
<xsl:template match="c[xs:integer(@n) = 1][xs:integer(@p) ! array{.}?*]">
<xsl:value-of select="@n"/>
</xsl:template>
<xsl:template match="a | b | c"/>
</xsl:stylesheet>
