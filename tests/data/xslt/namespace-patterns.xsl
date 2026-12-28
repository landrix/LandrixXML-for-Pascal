<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f" xmlns:d="urn:d" xmlns:p="urn:p"
  exclude-result-prefixes="xs f d p">
  <!-- which namespace nodes a pattern matches, those of a tree and
       mostly one without a parent -->
  <xsl:output indent="yes"/>
  <xsl:variable name="v" select="//namespace::p"/>
  <xsl:variable name="own" as="node()"><xsl:namespace name="p" select="'urn:p'"/></xsl:variable>
  <xsl:variable name="nodes" select="//namespace::*, $own"/>
  <xsl:template match="/">
    <out>
      <m1 pattern="namespace-node()"><xsl:apply-templates select="$nodes" mode="m1"/></m1>
      <m2 pattern="namespace::*"><xsl:apply-templates select="$nodes" mode="m2"/></m2>
      <m3 pattern="namespace::p"><xsl:apply-templates select="$nodes" mode="m3"/></m3>
      <m4 pattern="namespace::node()"><xsl:apply-templates select="$nodes" mode="m4"/></m4>
      <m5 pattern="node()"><xsl:apply-templates select="$nodes" mode="m5"/></m5>
      <m6 pattern="@*|node()"><xsl:apply-templates select="$nodes" mode="m6"/></m6>
      <m7 pattern="self::namespace-node()"><xsl:apply-templates select="$nodes" mode="m7"/></m7>
      <m8 pattern="descendant-or-self::namespace-node()"><xsl:apply-templates select="$nodes" mode="m8"/></m8>
      <m9 pattern="d:a/namespace::p"><xsl:apply-templates select="$nodes" mode="m9"/></m9>
      <m10 pattern="d:b/namespace-node()"><xsl:apply-templates select="$nodes" mode="m10"/></m10>
      <m11 pattern="d:a//namespace::p"><xsl:apply-templates select="$nodes" mode="m11"/></m11>
      <m12 pattern="/*/*/namespace::q"><xsl:apply-templates select="$nodes" mode="m12"/></m12>
      <m13 pattern="//namespace::p"><xsl:apply-templates select="$nodes" mode="m13"/></m13>
      <m14 pattern="/namespace::xml"><xsl:apply-templates select="$nodes" mode="m14"/></m14>
      <m15 pattern="."><xsl:apply-templates select="$nodes" mode="m15"/></m15>
      <m16 pattern=".[. instance of namespace-node()][name()='p']"><xsl:apply-templates select="$nodes" mode="m16"/></m16>
      <m17 pattern="namespace::*[. = 'urn:p']"><xsl:apply-templates select="$nodes" mode="m17"/></m17>
      <m18 pattern="namespace::*[2]"><xsl:apply-templates select="$nodes" mode="m18"/></m18>
      <m19 pattern="namespace::*[last()]"><xsl:apply-templates select="//namespace::*" mode="m19"/></m19>
      <m20 pattern="namespace::*:p"><xsl:apply-templates select="$nodes" mode="m20"/></m20>
      <m21 pattern="$v"><xsl:apply-templates select="$nodes" mode="m21"/></m21>
      <m22 pattern="@*|namespace::*"><xsl:apply-templates select="$nodes" mode="m22"/></m22>
      <m23 pattern="namespace-node() except namespace::xml"><xsl:apply-templates select="//namespace::*" mode="m23"/></m23>
      <m24 pattern="namespace::* intersect namespace::xml"><xsl:apply-templates select="$nodes" mode="m24"/></m24>
      <m25 pattern="(d:b|c)/(namespace::p|namespace::xml)"><xsl:apply-templates select="$nodes" mode="m25"/></m25>
      <m26 pattern="namespace::*/self::namespace-node()"><xsl:apply-templates select="$nodes" mode="m26"/></m26>
      <m27 pattern="namespace::p/self::node()"><xsl:apply-templates select="$nodes" mode="m27"/></m27>
      <m28 pattern="d:b/self::namespace-node()"><xsl:apply-templates select="$nodes" mode="m28"/></m28>
      <m29 pattern="self::p"><xsl:apply-templates select="$nodes" mode="m29"/></m29>
      <m30 pattern="self::*"><xsl:apply-templates select="$nodes" mode="m30"/></m30>
    </out>
  </xsl:template>
  <xsl:template match="namespace-node()" mode="m1"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="namespace::*" mode="m2"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="namespace::p" mode="m3"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="namespace::node()" mode="m4"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="node()" mode="m5"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="@*|node()" mode="m6"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="self::namespace-node()" mode="m7"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="descendant-or-self::namespace-node()" mode="m8"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="d:a/namespace::p" mode="m9"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="d:b/namespace-node()" mode="m10"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="d:a//namespace::p" mode="m11"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="/*/*/namespace::q" mode="m12"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="//namespace::p" mode="m13"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="/namespace::xml" mode="m14"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="." mode="m15"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match=".[. instance of namespace-node()][name()='p']" mode="m16"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="namespace::*[. = 'urn:p']" mode="m17"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="namespace::*[2]" mode="m18"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="namespace::*[last()]" mode="m19"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="namespace::*:p" mode="m20"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="$v" mode="m21"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="@*|namespace::*" mode="m22"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="namespace-node() except namespace::xml" mode="m23"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="namespace::* intersect namespace::xml" mode="m24"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="(d:b|c)/(namespace::p|namespace::xml)" mode="m25"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="namespace::*/self::namespace-node()" mode="m26"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="namespace::p/self::node()" mode="m27"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="d:b/self::namespace-node()" mode="m28"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="self::p" mode="m29"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
  <xsl:template match="self::*" mode="m30"><xsl:value-of select="concat('[', name(..), ':', name(), ']')"/></xsl:template>
</xsl:stylesheet>
