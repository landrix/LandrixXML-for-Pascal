<?xml version="1.0" encoding="UTF-8"?>
<!-- the collation html-ascii-case-insensitive (F&O 3.1 5.3.4) of xsl:key,
     xsl:sort, xsl:for-each-group and xsl:merge-key, literal, computed and
     relative to the static base URI -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="#all">
<xsl:output indent="yes" omit-xml-declaration="yes"/>
<xsl:variable name="h" select="'http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive'"/>
<xsl:key name="k" match="i" use="@v" collation="http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive"/>
<xsl:key name="kn" match="i" use="xs:decimal(@n)" collation="http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive"/>
<xsl:variable name="d"><i v="b" n="1"/><i v="B" n="1"/><i v="a" n="2"/><i v="C" n="3"/><i v="A" n="4"/><i v="_" n="5"/></xsl:variable>
<xsl:template match="/">
<r>
<e n="keys"><xsl:value-of select="key('k','a',$d)/@n, count(key('kn',1,$d))"/></e>
<e n="sort"><xsl:for-each select="$d/i"><xsl:sort select="@v" collation="http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive"/><xsl:value-of select="@v"/></xsl:for-each></e>
<e n="sortavt"><xsl:for-each select="$d/i"><xsl:sort select="@v" collation="{$h}" order="descending" case-order="upper-first"/><xsl:value-of select="@v"/></xsl:for-each></e>
<e n="sortcase"><xsl:for-each select="$d/i"><xsl:sort select="@v" collation="{$h}" case-order="lower-first"/><xsl:value-of select="@v"/></xsl:for-each></e>
<e n="sortrel" xml:base="http://www.w3.org/2005/xpath-functions/collation/"><xsl:for-each select="$d/i"><xsl:sort select="@v" collation="html-ascii-case-insensitive"/><xsl:value-of select="@v"/></xsl:for-each>
 <xsl:value-of select="compare('A','a','html-ascii-case-insensitive'), compare('A','a','codepoint'), sort(('b','A','B'),'html-ascii-case-insensitive')"/></e>
<e n="reldef" xml:base="http://www.w3.org/2005/xpath-functions/collation/" xsl:default-collation="html-ascii-case-insensitive"><xsl:value-of select="default-collation(), 'A'='a'"/></e>
<e n="group"><xsl:for-each-group select="$d/i" group-by="@v" collation="http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive"><xsl:value-of select="current-grouping-key(), count(current-group()),''"/></xsl:for-each-group></e>
<e n="groupadj"><xsl:for-each-group select="$d/i" group-adjacent="@v" collation="{$h}"><xsl:value-of select="current-grouping-key(), count(current-group()),''"/></xsl:for-each-group></e>
<e n="merge"><xsl:merge><xsl:merge-source name="a" select="'a','b'" ><xsl:merge-key select="." collation="http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive"/></xsl:merge-source><xsl:merge-source name="b" select="'A','C'" ><xsl:merge-key select="." collation="{$h}"/></xsl:merge-source><xsl:merge-action>[<xsl:value-of select="current-merge-key(), current-merge-group()"/>]</xsl:merge-action></xsl:merge></e>
</r>
</xsl:template>
</xsl:stylesheet>
