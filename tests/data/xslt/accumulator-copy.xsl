<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:err="http://www.w3.org/2005/xqt-errors"
  xmlns:a="urn:acc" exclude-result-prefixes="#all">
<!-- the accumulator values of copies (XSLT 3.0 18.2.10): copy-of() and snapshot() keep those of
     the originals (snapshot() also for the copied ancestors), xsl:copy-of with
     copy-accumulators="yes" too; without it, and for a copy put into a new tree, the values are
     computed in the new tree -->
<xsl:accumulator name="a:all" initial-value="0">
  <xsl:accumulator-rule match="fig" select="$value + 1"/>
</xsl:accumulator>
<xsl:mode use-accumulators="#all"/>
<xsl:template name="show">
  <xsl:param name="label"/>
  <xsl:param name="nodes"/>
  <xsl:for-each select="$nodes">
    <n l="{$label}" k="{name()}" alt="{@alt}" b="{accumulator-before('a:all')}" a="{accumulator-after('a:all')}"/>
  </xsl:for-each>
</xsl:template>
<xsl:template match="/">
  <xsl:variable name="c1" select="copy-of(doc/chap[2]/fig[2])"/>
  <xsl:variable name="c2" select="copy-of(doc/chap[2])"/>
  <xsl:variable name="c3" select="snapshot(doc/chap[2]/fig[1])"/>
  <xsl:variable name="c4" as="element()"><xsl:copy-of select="doc/chap[2]" copy-accumulators="yes"/></xsl:variable>
  <xsl:variable name="c5" as="element()"><xsl:copy-of select="doc/chap[2]" copy-accumulators="no"/></xsl:variable>
  <xsl:variable name="c6" as="element()"><xsl:copy-of select="doc/chap[2]"/></xsl:variable>
  <xsl:variable name="c7" select="copy-of(copy-of(doc/chap[2])/fig[2])"/>
  <xsl:variable name="c8" as="element()"><xsl:copy-of select="$c2/fig[1]" copy-accumulators="true"/></xsl:variable>
  <xsl:variable name="c9" select="copy-of(/)"/>
  <xsl:variable name="c10" select="copy-of(doc/chap[2]/text())"/>
  <xsl:variable name="c11" select="snapshot($c3)"/>
  <xsl:variable name="c12"><w><xsl:sequence select="copy-of(doc/chap[2]/fig[2])"/></w></xsl:variable>
  <xsl:variable name="c13" as="element()">
    <xsl:for-each select="doc/chap[2]/fig[2]"><xsl:copy-of select="." copy-accumulators="1"/></xsl:for-each>
  </xsl:variable>
  <out>
    <xsl:call-template name="show"><xsl:with-param name="label" select="'copy-of'"/><xsl:with-param name="nodes" select="$c1"/></xsl:call-template>
    <xsl:call-template name="show"><xsl:with-param name="label" select="'copy-of-chap'"/><xsl:with-param name="nodes" select="$c2/descendant-or-self::node()"/></xsl:call-template>
    <xsl:call-template name="show"><xsl:with-param name="label" select="'snapshot'"/><xsl:with-param name="nodes" select="$c3/ancestor-or-self::node()"/></xsl:call-template>
    <xsl:call-template name="show"><xsl:with-param name="label" select="'copy-yes'"/><xsl:with-param name="nodes" select="$c4/descendant-or-self::*"/></xsl:call-template>
    <xsl:call-template name="show"><xsl:with-param name="label" select="'copy-no'"/><xsl:with-param name="nodes" select="$c5/descendant-or-self::*"/></xsl:call-template>
    <xsl:call-template name="show"><xsl:with-param name="label" select="'copy'"/><xsl:with-param name="nodes" select="$c6/descendant-or-self::*"/></xsl:call-template>
    <xsl:call-template name="show"><xsl:with-param name="label" select="'copy-of-copy'"/><xsl:with-param name="nodes" select="$c7"/></xsl:call-template>
    <xsl:call-template name="show"><xsl:with-param name="label" select="'copy-yes-of-copy'"/><xsl:with-param name="nodes" select="$c8"/></xsl:call-template>
    <xsl:call-template name="show"><xsl:with-param name="label" select="'copy-of-document'"/><xsl:with-param name="nodes" select="$c9/descendant-or-self::node()"/></xsl:call-template>
    <xsl:call-template name="show"><xsl:with-param name="label" select="'copy-of-text'"/><xsl:with-param name="nodes" select="$c10"/></xsl:call-template>
    <xsl:call-template name="show"><xsl:with-param name="label" select="'snapshot-of-snapshot'"/><xsl:with-param name="nodes" select="$c11/ancestor-or-self::node()"/></xsl:call-template>
    <xsl:call-template name="show"><xsl:with-param name="label" select="'in-tree'"/><xsl:with-param name="nodes" select="$c12//fig"/></xsl:call-template>
    <xsl:call-template name="show"><xsl:with-param name="label" select="'copy-yes-context'"/><xsl:with-param name="nodes" select="$c13"/></xsl:call-template>
  </out>
</xsl:template>
</xsl:stylesheet>
