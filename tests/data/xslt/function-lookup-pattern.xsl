<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:fn="http://www.w3.org/2005/xpath-functions"
  exclude-result-prefixes="xs fn">
<!-- an error in the first predicate on the third a; a second predicate
     with function-lookup (whatever it looks up) keeps the a before it
     only, one without it is evaluated on each a alone -->
<xsl:template match="/">
<o><xsl:apply-templates select="r/a"/>|<xsl:apply-templates select="r/a" mode="p"/>|<xsl:apply-templates select="r/a" mode="l"/>|<xsl:apply-templates select="r/a" mode="n"/>|<xsl:apply-templates select="r/a" mode="s"/>|<xsl:apply-templates select="r/a" mode="f"/></o>
</xsl:template>
<xsl:template match="a[if (@bad) then error() else true()][exists(function-lookup(xs:QName('fn:abs'), 1))]">
<xsl:value-of select="@n"/>
</xsl:template>
<xsl:template match="a[if (@bad) then error() else true()][function-lookup(xs:QName('fn:position'), 0)() le 4]" mode="p">
<xsl:value-of select="@n"/>
</xsl:template>
<xsl:template match="a[if (@bad) then error() else true()][let $f := function-lookup(xs:QName('fn:abs'), 1) return exists($f)]" mode="l">
<xsl:value-of select="@n"/>
</xsl:template>
<xsl:template match="a[if (@bad) then error() else true()][exists(abs#1)]" mode="n">
<xsl:value-of select="@n"/>
</xsl:template>
<!-- sort and filter pass the number 1 on: a position -->
<xsl:template match="a[if (@bad) then error() else true()][1 ! sort(.)]" mode="s">
<xsl:value-of select="@n"/>
</xsl:template>
<xsl:template match="a[if (@bad) then error() else true()][1 ! filter(., function($x) { true() })]" mode="f">
<xsl:value-of select="@n"/>
</xsl:template>
<xsl:template match="a" mode="#all"/>
</xsl:stylesheet>
